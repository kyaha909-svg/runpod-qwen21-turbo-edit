"""Generate setup-on-pod.sh: one-command setup for an official RunPod
ComfyUI pod (installs ComfyUI-GGUF, downloads the 3 model files, installs
the edit workflows, restarts ComfyUI). Workflow JSONs are embedded as
heredocs so the script is fully self-contained.
"""
import os

HERE = os.path.dirname(os.path.abspath(__file__))

HEADER = r"""#!/usr/bin/env bash
# Qwen-Image-2.1 Viggle Turbo (GGUF) image-edit setup for an official
# RunPod ComfyUI pod (runpod/comfyui image). Run it in the pod's web
# terminal or Jupyter terminal:
#   bash setup-on-pod.sh
# It installs ComfyUI-GGUF, downloads ~14.2 GB of models, installs the
# edit workflows, and restarts ComfyUI on port 8188.
set -euo pipefail

QUANT="${GGUF_QUANT:-Q6_K}"
case "$QUANT" in Q3_K_M|Q4_K_S|Q4_K_M|Q5_K_M|Q6_K|Q8_0) ;; *)
  echo "ERROR: bad GGUF_QUANT=$QUANT" >&2; exit 1;; esac
DIT_FILE="qwen_image_2.1_turbo_${QUANT}.gguf"
DIT_URL="https://huggingface.co/Abiray/Qwen-Image-2.1-viggle-4-steps-turbo-GGUF/resolve/main/${DIT_FILE}"
ENC_FILE="qwen3vl_8b_int8_convrot.safetensors"
ENC_URL="https://huggingface.co/Comfy-Org/Qwen-Image-2.1/resolve/main/text_encoders/${ENC_FILE}"
VAE_FILE="qwen_image_2.1_vae_bf16.safetensors"
VAE_URL="https://huggingface.co/Comfy-Org/Qwen-Image-2.1/resolve/main/vae/${VAE_FILE}"
# MODEL_SET: "gguf" (default), "int8-lora" (int8 DiT + Turbo LoRA, for the
# 2048x2048 workflow), or "arch-moss" (Arch Forge MOSS Turbo upscaler).
MODEL_SET="${MODEL_SET:-gguf}"
case "$MODEL_SET" in gguf|int8-lora|arch-moss) ;; *)
  echo "ERROR: bad MODEL_SET=$MODEL_SET" >&2; exit 1;; esac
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
export HF_HOME="${HF_HOME:-/workspace/.cache/huggingface}"
INT8_DIT_FILE="qwen_image_2.1_int8_convrot.safetensors"
INT8_DIT_URL="https://huggingface.co/Comfy-Org/Qwen-Image-2.1/resolve/main/diffusion_models/${INT8_DIT_FILE}"
LORA_FILE="qwen_image_2.1_turbo_lora_avg_rank_178_bf16.safetensors"
LORA_URL="https://huggingface.co/Comfy-Org/Qwen-Image-2.1/resolve/main/loras/${LORA_FILE}"

echo "== Finding ComfyUI =="
COMFY_DIR=""
for d in /workspace/runpod-slim/ComfyUI /workspace/ComfyUI /opt/ComfyUI "$HOME/ComfyUI"; do
  if [ -f "$d/main.py" ]; then COMFY_DIR="$d"; break; fi
done
if [ -z "$COMFY_DIR" ]; then
  COMFY_DIR="$(find /workspace -maxdepth 4 -name main.py -path '*ComfyUI*' 2>/dev/null | head -n1 | xargs -r dirname)"
fi
[ -n "$COMFY_DIR" ] && [ -f "$COMFY_DIR/main.py" ] || { echo "ERROR: ComfyUI not found under /workspace" >&2; exit 1; }
echo "ComfyUI: $COMFY_DIR"
cd "$COMFY_DIR"

echo "== Python environment =="
PY="python3"
for v in .venv-cu128 .venv-cu130 .venv-cu132 .venv venv; do
  if [ -x "$v/bin/python" ]; then PY="$COMFY_DIR/$v/bin/python"; break; fi
done
echo "python: $PY ($($PY --version 2>&1))"

if [ "$MODEL_SET" = "arch-moss" ]; then
  echo "== Arch Forge node packs =="
  [ -d custom_nodes/arch_forge ] || git clone --depth 1 https://github.com/jilt/ArchForge.git custom_nodes/arch_forge
  [ -d custom_nodes/comfyui_controlnet_aux ] || git clone --depth 1 https://github.com/Fannovel16/comfyui_controlnet_aux.git custom_nodes/comfyui_controlnet_aux
  [ -d custom_nodes/was-node-suite-comfyui ] || git clone --depth 1 https://github.com/WASasquatch/was-node-suite-comfyui.git custom_nodes/was-node-suite-comfyui
  "$PY" -m pip install -q "opencv-python>=4.8.0" einops omegaconf addict yacs scikit-image
  grep -q "TextEncodeMOSSImageEdit" comfy_extras/nodes_moss_image.py \
    || { echo "ERROR: this ComfyUI is too old for MOSS-Image (no TextEncodeMOSSImageEdit)" >&2; exit 1; }
else
  echo "== ComfyUI-GGUF =="
  if [ ! -d custom_nodes/ComfyUI-GGUF ]; then
    git clone --depth 1 https://github.com/city96/ComfyUI-GGUF.git custom_nodes/ComfyUI-GGUF
  fi
  "$PY" -m pip install -q -r custom_nodes/ComfyUI-GGUF/requirements.txt
  "$PY" -m pip install -q -U "gguf>=0.13.0"
  grep -q "TextEncodeQwenImage21" comfy_extras/nodes_qwen.py \
    || { echo "ERROR: this ComfyUI is too old for Qwen-Image 2.1 (no TextEncodeQwenImage21)" >&2; exit 1; }
fi

echo "== Models (skips files already downloaded) =="
dl() { # url dest
  if [ -s "$2" ]; then echo "have: $2"; else
    echo "downloading: $1"; wget -c --tries=5 -O "$2.part" "$1" && mv "$2.part" "$2"; fi
}
mkdir -p models/diffusion_models models/text_encoders models/vae models/loras models/upscale_models input
if [ "$MODEL_SET" = "arch-moss" ]; then
  dl "$ARCH_DIT_URL" "models/diffusion_models/$ARCH_DIT_FILE"
  dl "$ARCH_ENC_URL" "models/text_encoders/$ARCH_ENC_FILE"
  dl "$ARCH_VAE_URL" "models/vae/$ARCH_VAE_FILE"
  dl "$ARCH_DEPTH_URL" "models/loras/$ARCH_DEPTH_LORA"
  dl "$ARCH_CANNY_URL" "models/loras/$ARCH_CANNY_LORA"
  dl "$ARCH_PULSE_URL" "models/upscale_models/$ARCH_PULSE_FILE"
  dl "https://raw.githubusercontent.com/jilt/ArchForge/main/examples/urban-purple-jungle_00009_.png" "input/archforge-test-input.png"
elif [ "$MODEL_SET" = "int8-lora" ]; then
  dl "$INT8_DIT_URL" "models/diffusion_models/$INT8_DIT_FILE"
  dl "$LORA_URL" "models/loras/$LORA_FILE"
  dl "$ENC_URL" "models/text_encoders/$ENC_FILE"
  dl "$VAE_URL" "models/vae/$VAE_FILE"
else
  dl "$DIT_URL" "models/diffusion_models/$DIT_FILE"
  dl "$ENC_URL" "models/text_encoders/$ENC_FILE"
  dl "$VAE_URL" "models/vae/$VAE_FILE"
fi
ls -lh models/diffusion_models/ models/text_encoders/ models/vae/ models/loras/ models/upscale_models/

echo "== Workflows =="
mkdir -p user/default/workflows
"""

FOOTER = r"""
# Hide the workflows whose models this MODEL_SET did not download
if [ "$MODEL_SET" = "arch-moss" ]; then
  rm -f user/default/workflows/qwen21_turbo_edit.json \
        user/default/workflows/qwen21_turbo_edit_2ref.json \
        user/default/workflows/qwen_image_2_1_turbo_image_edit_2048x2048.json
elif [ "$MODEL_SET" = "int8-lora" ]; then
  rm -f user/default/workflows/qwen21_turbo_edit.json \
        user/default/workflows/qwen21_turbo_edit_2ref.json \
        user/default/workflows/archforge_moss_turbo.json
else
  rm -f user/default/workflows/qwen_image_2_1_turbo_image_edit_2048x2048.json \
        user/default/workflows/archforge_moss_turbo.json
fi

echo "== Restarting ComfyUI =="
pkill -f "main.py.*8188" 2>/dev/null || true
sleep 3
EXTRA=""
VRAM_MIB="$(nvidia-smi --query-gpu=memory.total --format=csv,noheader,nounits 2>/dev/null | head -n1 || echo 0)"
VRAM_MIB="${VRAM_MIB//[^0-9]/}"
if [ -n "$VRAM_MIB" ] && [ "$VRAM_MIB" -le 16384 ]; then EXTRA="--lowvram"; fi
nohup "$PY" main.py --listen 0.0.0.0 --port 8188 $EXTRA > /workspace/comfyui-qwen.log 2>&1 &
sleep 20
tail -n 20 /workspace/comfyui-qwen.log || true
echo
echo "DONE. Open the pod's HTTP service for port 8188, then:"
if [ "$MODEL_SET" = "arch-moss" ]; then
  echo "  Workflow menu -> archforge_moss_turbo"
  echo "  Load Image starts with archforge-test-input.png; swap in your own image."
else
  echo "  Workflow menu -> qwen21_turbo_edit (1 reference image)"
  echo "  KSampler stays at steps 4 / cfg 1.0 / euler / simple."
fi
"""


def heredoc(filename: str, content: str) -> str:
    assert "WORKFLOW_EOF" not in content
    return (f"cat > user/default/workflows/{filename} <<'WORKFLOW_EOF'\n"
            f"{content}\nWORKFLOW_EOF\n")


def main():
    parts = [HEADER]
    # WAS compatibility patch, applied on the pod for arch-moss
    with open(os.path.join(HERE, "patches", "patch_archforge_was.py")) as f:
        patch_src = f.read().rstrip("\n")
    assert "PATCH_EOF" not in patch_src
    parts.append(
        "if [ \"$MODEL_SET\" = \"arch-moss\" ]; then\n"
        "cat > /tmp/patch_archforge_was.py <<'PATCH_EOF'\n"
        f"{patch_src}\nPATCH_EOF\n"
        "\"$PY\" /tmp/patch_archforge_was.py custom_nodes/arch_forge/arch_forge_node.py\n"
        "fi\n\n"
    )
    for name in ("qwen21_turbo_edit.json", "qwen21_turbo_edit_2ref.json",
                 "qwen_image_2_1_turbo_image_edit_2048x2048.json",
                 "archforge_moss_turbo.json"):
        with open(os.path.join(HERE, "workflows", name)) as f:
            parts.append(heredoc(name, f.read().rstrip("\n")))
    parts.append(FOOTER)
    out = os.path.join(HERE, "setup-on-pod.sh")
    with open(out, "w") as f:
        f.write("".join(parts))
    os.chmod(out, 0o755)
    print("wrote", out)


if __name__ == "__main__":
    main()
