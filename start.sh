#!/usr/bin/env bash
# First boot: download the 3 model files to the persistent volume (/workspace),
# link them into ComfyUI, then launch ComfyUI on port 8188.
# Later boots: files already exist -> download is skipped, ComfyUI starts fast.
set -euo pipefail

COMFY_DIR="${COMFY_DIR:-/opt/ComfyUI}"
MODELS_DIR="${WORKSPACE_DIR:-/workspace}/models"
PORT="${COMFY_PORT:-8188}"
QUANT="${GGUF_QUANT:-Q4_K_M}"

case "$QUANT" in
  Q3_K_M|Q4_K_S|Q4_K_M|Q5_K_M|Q6_K|Q8_0) ;;
  *) echo "[start] ERROR: GGUF_QUANT=$QUANT is not a valid quant. Use Q3_K_M / Q4_K_S / Q4_K_M / Q5_K_M / Q6_K / Q8_0" >&2; exit 1 ;;
esac

DIT_FILE="qwen_image_2.1_turbo_${QUANT}.gguf"
DIT_URL="https://huggingface.co/Abiray/Qwen-Image-2.1-viggle-4-steps-turbo-GGUF/resolve/main/${DIT_FILE}"
ENC_FILE="qwen3vl_8b_int8_convrot.safetensors"
ENC_URL="https://huggingface.co/Comfy-Org/Qwen-Image-2.1/resolve/main/text_encoders/${ENC_FILE}"
VAE_FILE="qwen_image_2.1_vae_bf16.safetensors"
VAE_URL="https://huggingface.co/Comfy-Org/Qwen-Image-2.1/resolve/main/vae/${VAE_FILE}"

# MODEL_SET: "gguf" (default) = Abiray GGUF DiT above.
# "int8-lora" = Comfy-Org int8 safetensors DiT + Turbo LoRA, used by the
# bundled 2048x2048 workflow (qwen_image_2_1_turbo_image_edit_2048x2048.json).
# "arch-moss" = Arch Forge MOSS Turbo creative upscaler (archforge_moss_turbo
# workflow): Juggernaut Moss Turbo int8 + Qwen3.5-9B w4a8 encoder + FLUX.2
# small VAE + depth/canny control LoRAs + PULSE upscaler (~13.6 GB total).
# The int8 file is used instead of the benchmark's fp8_scaled file, which is
# very slow on Ampere/Turing GPUs (A5000/3090/T4).
MODEL_SET="${MODEL_SET:-gguf}"
INT8_DIT_FILE="qwen_image_2.1_int8_convrot.safetensors"
INT8_DIT_URL="https://huggingface.co/Comfy-Org/Qwen-Image-2.1/resolve/main/diffusion_models/${INT8_DIT_FILE}"
LORA_FILE="qwen_image_2.1_turbo_lora_avg_rank_178_bf16.safetensors"
LORA_URL="https://huggingface.co/Comfy-Org/Qwen-Image-2.1/resolve/main/loras/${LORA_FILE}"

ARCH_DIT_FILE="juggernaut_moss_turbo_v1_int8_convrot.safetensors"
ARCH_DIT_URL="https://huggingface.co/Kandoo/Juggernaut-Moss-Turbo-Beta/resolve/main/${ARCH_DIT_FILE}"
ARCH_ENC_FILE="qwen3.5_9b_w4a8_gptq.safetensors"
ARCH_ENC_URL="https://huggingface.co/Comfy-Org/MOSS-Image/resolve/main/text_encoders/${ARCH_ENC_FILE}"
ARCH_VAE_FILE="flux2-vae_small.safetensors"
ARCH_VAE_URL="https://huggingface.co/Comfy-Org/MOSS-Image/resolve/main/vae/${ARCH_VAE_FILE}"
ARCH_DEPTH_LORA="moss_image_sft_depth_control_lora.safetensors"
ARCH_DEPTH_URL="https://huggingface.co/thedeoxen/MOSS-Image-depth-control-lora/resolve/main/${ARCH_DEPTH_LORA}"
ARCH_CANNY_LORA="moss_image_sft_canny_control_lora.safetensors"
ARCH_CANNY_URL="https://huggingface.co/thedeoxen/MOSS-Image-canny-control-lora/resolve/main/${ARCH_CANNY_LORA}"
ARCH_PULSE_FILE="4xLocalSRPhoto_PULSE-96x12.safetensors"
ARCH_PULSE_URL="https://huggingface.co/HerRei/localsr-models/resolve/main/${ARCH_PULSE_FILE}"
ARCH_TEST_IMAGE="archforge-test-input.png"
ARCH_TEST_IMAGE_URL="https://raw.githubusercontent.com/jilt/ArchForge/main/examples/urban-purple-jungle_00009_.png"

case "$MODEL_SET" in
  gguf|int8-lora|arch-moss) ;;
  *) echo "[start] ERROR: MODEL_SET=$MODEL_SET is not valid. Use gguf / int8-lora / arch-moss" >&2; exit 1 ;;
esac

# Keep the Hugging Face cache (MiDaS depth model for Arch Forge) on the volume
export HF_HOME="${HF_HOME:-${WORKSPACE_DIR:-/workspace}/.cache/huggingface}"

mkdir -p \
  "$MODELS_DIR/diffusion_models" \
  "$MODELS_DIR/text_encoders" \
  "$MODELS_DIR/vae" \
  "$MODELS_DIR/loras" \
  "$MODELS_DIR/upscale_models" \
  "$HF_HOME" \
  "$COMFY_DIR/user/default/workflows"

# Public, ungated repos -> HF_TOKEN is optional. Pass it only if you set one.
AUTH=()
if [ -n "${HF_TOKEN:-}" ]; then AUTH=(-H "Authorization: Bearer ${HF_TOKEN}"); fi

download() { # $1=url  $2=dest — skip when a non-empty file is already there
  if [ -s "$2" ]; then
    echo "[start] already downloaded: $2"
  else
    echo "[start] downloading: $1 -> $2"
    wget -c --tries=5 --timeout=60 "${AUTH[@]}" -O "$2.part" "$1" && mv "$2.part" "$2"
  fi
}

if [ "$MODEL_SET" = "arch-moss" ]; then
  download "$ARCH_DIT_URL" "$MODELS_DIR/diffusion_models/$ARCH_DIT_FILE"
  download "$ARCH_ENC_URL" "$MODELS_DIR/text_encoders/$ARCH_ENC_FILE"
  download "$ARCH_VAE_URL" "$MODELS_DIR/vae/$ARCH_VAE_FILE"
  download "$ARCH_DEPTH_URL" "$MODELS_DIR/loras/$ARCH_DEPTH_LORA"
  download "$ARCH_CANNY_URL" "$MODELS_DIR/loras/$ARCH_CANNY_LORA"
  download "$ARCH_PULSE_URL" "$MODELS_DIR/upscale_models/$ARCH_PULSE_FILE"
elif [ "$MODEL_SET" = "int8-lora" ]; then
  download "$INT8_DIT_URL" "$MODELS_DIR/diffusion_models/$INT8_DIT_FILE"
  download "$LORA_URL" "$MODELS_DIR/loras/$LORA_FILE"
  download "$ENC_URL" "$MODELS_DIR/text_encoders/$ENC_FILE"
  download "$VAE_URL" "$MODELS_DIR/vae/$VAE_FILE"
else
  download "$DIT_URL" "$MODELS_DIR/diffusion_models/$DIT_FILE"
  download "$ENC_URL" "$MODELS_DIR/text_encoders/$ENC_FILE"
  download "$VAE_URL" "$MODELS_DIR/vae/$VAE_FILE"
fi

# Link the volume models into ComfyUI's model folders (idempotent)
for sub in diffusion_models text_encoders vae loras upscale_models; do
  mkdir -p "$COMFY_DIR/models/$sub"
  for f in "$MODELS_DIR/$sub"/*; do
    [ -e "$f" ] || continue
    ln -sf "$f" "$COMFY_DIR/models/$sub/$(basename "$f")"
  done
done

# Keep input/output on the volume so results survive a pod restart.
# ComfyUI ships real input/ and output/ directories; ln -sfn cannot replace
# a real directory and would abort this script (set -e), so remove them first.
mkdir -p "${WORKSPACE_DIR:-/workspace}/input" "${WORKSPACE_DIR:-/workspace}/output"
for d in input output; do
  if [ -d "$COMFY_DIR/$d" ] && [ ! -L "$COMFY_DIR/$d" ]; then rm -rf "$COMFY_DIR/$d"; fi
  ln -sfn "${WORKSPACE_DIR:-/workspace}/$d" "$COMFY_DIR/$d"
done

# Arch Forge test input image (the workflow's LoadImage points at it)
if [ "$MODEL_SET" = "arch-moss" ]; then
  download "$ARCH_TEST_IMAGE_URL" "${WORKSPACE_DIR:-/workspace}/input/$ARCH_TEST_IMAGE"
fi

# Refresh the bundled workflows and point their GGUF loader at the quant
# this boot actually downloaded (GGUF_QUANT), whatever the image default was.
cp -f /opt/workflows/*.json "$COMFY_DIR/user/default/workflows/" 2>/dev/null || true
sed -i "s/qwen_image_2.1_turbo_[A-Za-z0-9_]*\.gguf/${DIT_FILE}/g" \
  "$COMFY_DIR/user/default/workflows/"*.json 2>/dev/null || true

# Hide the workflows whose models this MODEL_SET did not download
if [ "$MODEL_SET" = "arch-moss" ]; then
  rm -f "$COMFY_DIR/user/default/workflows/qwen21_turbo_edit.json" \
        "$COMFY_DIR/user/default/workflows/qwen21_turbo_edit_2ref.json" \
        "$COMFY_DIR/user/default/workflows/qwen_image_2_1_turbo_image_edit_2048x2048.json"
elif [ "$MODEL_SET" = "int8-lora" ]; then
  rm -f "$COMFY_DIR/user/default/workflows/qwen21_turbo_edit.json" \
        "$COMFY_DIR/user/default/workflows/qwen21_turbo_edit_2ref.json" \
        "$COMFY_DIR/user/default/workflows/archforge_moss_turbo.json"
else
  rm -f "$COMFY_DIR/user/default/workflows/qwen_image_2_1_turbo_image_edit_2048x2048.json" \
        "$COMFY_DIR/user/default/workflows/archforge_moss_turbo.json"
fi

# VRAM flag: auto = --lowvram at <=16 GB VRAM, normal at >16 GB.
# Set LOWVRAM=on / off to force it.
EXTRA_ARGS=""
case "${LOWVRAM:-auto}" in
  on|1) EXTRA_ARGS="--lowvram" ;;
  off|0) EXTRA_ARGS="" ;;
  *)
    VRAM_MIB="$(nvidia-smi --query-gpu=memory.total --format=csv,noheader,nounits 2>/dev/null | head -n1 || echo 0)"
    VRAM_MIB="${VRAM_MIB//[^0-9]/}"
    if [ -n "$VRAM_MIB" ] && [ "$VRAM_MIB" -le 16384 ]; then EXTRA_ARGS="--lowvram"; fi
    echo "[start] GPU VRAM: ${VRAM_MIB:-unknown} MiB (extra args: '${EXTRA_ARGS}')"
    ;;
esac

echo "[start] Launching ComfyUI on port $PORT (model set: $MODEL_SET, quant: $QUANT)"
# Optional JupyterLab on 8888 (the template exposes it as an HTTP port).
# Guarded: if jupyter is not installed, this is a no-op log line.
if command -v jupyter >/dev/null 2>&1; then
  nohup jupyter lab --ip=0.0.0.0 --port=8888 --no-browser --allow-root \
    --ServerApp.token='' --ServerApp.password='' \
    --ServerApp.root_dir="${WORKSPACE_DIR:-/workspace}" \
    > /tmp/jupyter.log 2>&1 &
  echo "[start] JupyterLab launching on port 8888"
else
  echo "[start] jupyter not found; skipping JupyterLab"
fi

cd "$COMFY_DIR"
# shellcheck disable=SC2086
exec python main.py --listen 0.0.0.0 --port "$PORT" $EXTRA_ARGS
