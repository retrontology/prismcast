#!/bin/bash
# Copyright(C) 2024-2026, HJD (https://github.com/hjdhjd). All rights reserved.
#
# docker-chrome-wrapper.sh: Chrome launcher for the PrismCast container - disables sandboxing (required when running as root in Docker) and enables GPU hardware
# acceleration, adapting the flag set to the GPU vendor at runtime.

# Chrome features enabled on every GPU. VaapiVideoDecoder and VaapiVideoEncoder route video through VA-API when a driver is available, and VaapiIgnoreDriverChecks
# bypasses Chrome's driver allowlist so acceleration works with drivers Chrome hasn't explicitly vetted.
CHROME_FEATURES="VaapiVideoDecoder,VaapiVideoEncoder,AcceleratedVideoEncoder,VaapiIgnoreDriverChecks"
EXTRA_FLAGS=()

# NVIDIA GPUs can't use the default GLX path under Xvfb (the virtual display has no NVIDIA X driver), but ANGLE's Vulkan backend talks to the GPU directly through
# the injected NVIDIA Vulkan ICD, giving hardware-accelerated rendering, compositing, and WebGL. The Vulkan feature moves Skia onto native Vulkan as well. Video
# decode stays in software for now: Chrome's VA-API path needs DRI3/GBM native-pixmap sharing that neither Xvfb-on-NVIDIA nor Chrome's Vulkan mode provides
# (VA-API decode is cleanly rejected as unsupported under Vulkan, so leaving the VA-API features enabled is safe and lights up automatically if Chrome ever
# supports the combination). nvidia-smi is injected by the NVIDIA Container Toolkit when the container runs with --gpus, so a successful query identifies an
# NVIDIA host.
if command -v nvidia-smi > /dev/null 2>&1 && nvidia-smi > /dev/null 2>&1; then

  CHROME_FEATURES="${CHROME_FEATURES},VaapiOnNvidiaGPUs,Vulkan"
  EXTRA_FLAGS+=("--use-angle=vulkan")
fi

# Chrome honors only the last occurrence of --enable-features, and callers (Puppeteer among them) append their own instance after ours. To keep both sets active,
# strip any --enable-features arguments from the caller's flags and fold their values into ours, emitting a single merged flag after the caller's arguments.
CALLER_ARGS=()
for arg in "$@"; do

  if [[ "$arg" == --enable-features=* ]]; then

    CHROME_FEATURES="${CHROME_FEATURES},${arg#--enable-features=}"
  else

    CALLER_ARGS+=("$arg")
  fi
done

# CHROME_EXTRA_FLAGS lets operators append or override Chrome flags without rebuilding the image (Chrome honors the last occurrence of a repeated flag, so an
# override in CHROME_EXTRA_FLAGS wins over the defaults above, and an --enable-features here intentionally replaces the merged set). Word-split deliberately so
# multiple flags can be passed in one variable.
# shellcheck disable=SC2206
USER_FLAGS=(${CHROME_EXTRA_FLAGS:-})

exec /usr/bin/google-chrome-stable --no-sandbox --disable-setuid-sandbox --disable-gpu-sandbox --ignore-gpu-blocklist "${EXTRA_FLAGS[@]}" "${CALLER_ARGS[@]}" --enable-features="${CHROME_FEATURES}" "${USER_FLAGS[@]}"
