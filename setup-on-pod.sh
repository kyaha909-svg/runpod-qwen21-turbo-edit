#!/usr/bin/env bash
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
if [ "$MODEL_SET" = "arch-moss" ]; then
cat > /tmp/patch_archforge_was.py <<'PATCH_EOF'
"""Patch ArchForge for the current WAS Node Suite node signatures.

ArchForge (checked 2026-12-15, commit 0923b57) calls the WAS SSAO node with
the pre-rebuild argument names (depth_images / tile_size / 'True'/'False'
strings). Current WAS Node Suite renamed them (height_maps, boolean
enable_specular_masking, plus height_scale/ray_count/step_count/angle_bias/
precision), so enabling SSAO would raise TypeError. The SDXL canny filter
call has the same string-boolean issue.

Usage: python patch_archforge_was.py /path/to/arch_forge_node.py
Idempotent: exits 0 without changes when already patched.
"""
import sys

REPLACEMENTS = [
    (
        "enable_threshold='true' if p['canny_enable_threshold'] else 'false'",
        "enable_threshold=bool(p['canny_enable_threshold'])",
    ),
    (
        """            composite = call_node('Image SSAO (Ambient Occlusion)', images=decoded, depth_images=ao_depth,
                strength=p['ssao_strength'], radius=p['ssao_radius'], ao_blur=p['ssao_blur'],
                specular_threshold=p['ssao_specular_threshold'],
                enable_specular_masking='True' if p['ssao_enable_specular'] else 'False', tile_size=p['ssao_tile_size'])[0]""",
        """            composite = call_node('Image SSAO (Ambient Occlusion)', images=decoded, height_maps=ao_depth,
                strength=p['ssao_strength'], radius=p['ssao_radius'], height_scale=64.0,
                ray_count=16, step_count=16, angle_bias=0.15, ao_blur=p['ssao_blur'],
                specular_threshold=p['ssao_specular_threshold'],
                enable_specular_masking=bool(p['ssao_enable_specular']),
                precision='32 bit float')[0]""",
    ),
]


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    path = sys.argv[1]
    with open(path) as f:
        src = f.read()
    if "height_maps=ao_depth" in src and "enable_threshold=bool(" in src:
        print(f"already patched: {path}")
        return 0
    for old, new in REPLACEMENTS:
        if old not in src:
            print(f"ERROR: pattern not found in {path}:\n{old}", file=sys.stderr)
            return 1
        src = src.replace(old, new, 1)
    with open(path, "w") as f:
        f.write(src)
    print(f"patched: {path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
PATCH_EOF
"$PY" /tmp/patch_archforge_was.py custom_nodes/arch_forge/arch_forge_node.py
fi

cat > user/default/workflows/qwen21_turbo_edit.json <<'WORKFLOW_EOF'
{
  "id": "qwen21-turbo-edit-1ref",
  "revision": 0,
  "last_node_id": 10,
  "last_link_id": 10,
  "nodes": [
    {
      "id": 1,
      "type": "UnetLoaderGGUF",
      "pos": [
        40,
        40
      ],
      "size": [
        330,
        60
      ],
      "order": 0,
      "inputs": [],
      "outputs": [
        {
          "name": "MODEL",
          "type": "MODEL",
          "links": [
            1
          ]
        }
      ],
      "widgets_values": [
        "qwen_image_2.1_turbo_Q6_K.gguf"
      ],
      "title": "Unet Loader (GGUF) — Turbo",
      "flags": {},
      "mode": 0,
      "properties": {
        "Node name for S&R": "UnetLoaderGGUF"
      }
    },
    {
      "id": 2,
      "type": "CLIPLoader",
      "pos": [
        40,
        140
      ],
      "size": [
        330,
        110
      ],
      "order": 1,
      "inputs": [],
      "outputs": [
        {
          "name": "CLIP",
          "type": "CLIP",
          "links": [
            2
          ]
        }
      ],
      "widgets_values": [
        "qwen3vl_8b_int8_convrot.safetensors",
        "qwen_image",
        "default"
      ],
      "title": "Load CLIP — Qwen3-VL 8B int8",
      "flags": {},
      "mode": 0,
      "properties": {
        "Node name for S&R": "CLIPLoader"
      }
    },
    {
      "id": 3,
      "type": "VAELoader",
      "pos": [
        40,
        290
      ],
      "size": [
        330,
        60
      ],
      "order": 2,
      "inputs": [],
      "outputs": [
        {
          "name": "VAE",
          "type": "VAE",
          "links": [
            3,
            4
          ]
        }
      ],
      "widgets_values": [
        "qwen_image_2.1_vae_bf16.safetensors"
      ],
      "flags": {},
      "mode": 0,
      "properties": {
        "Node name for S&R": "VAELoader"
      }
    },
    {
      "id": 4,
      "type": "LoadImage",
      "pos": [
        40,
        400
      ],
      "size": [
        330,
        380
      ],
      "order": 3,
      "inputs": [],
      "outputs": [
        {
          "name": "IMAGE",
          "type": "IMAGE",
          "links": [
            5
          ]
        },
        {
          "name": "MASK",
          "type": "MASK",
          "links": null
        }
      ],
      "widgets_values": [
        "example.png",
        "image"
      ],
      "title": "Load Image — edit target (image_1)",
      "flags": {},
      "mode": 0,
      "properties": {
        "Node name for S&R": "LoadImage"
      }
    },
    {
      "id": 5,
      "type": "TextEncodeQwenImage21",
      "pos": [
        430,
        40
      ],
      "size": [
        440,
        340
      ],
      "order": 5,
      "inputs": [
        {
          "name": "clip",
          "type": "CLIP",
          "link": 2
        },
        {
          "name": "vae",
          "type": "VAE",
          "link": 3
        },
        {
          "name": "images.image_1",
          "shape": 7,
          "type": "IMAGE",
          "link": 5
        }
      ],
      "outputs": [
        {
          "name": "positive",
          "type": "CONDITIONING",
          "links": [
            6
          ]
        },
        {
          "name": "negative",
          "type": "CONDITIONING",
          "links": [
            7
          ]
        },
        {
          "name": "latent",
          "type": "LATENT",
          "links": [
            8
          ]
        }
      ],
      "widgets_values": [
        "Change the background to a rainy cyberpunk street at night, keeping the person's face, pose and clothes unchanged.",
        "",
        1024
      ],
      "title": "Text Encode Qwen Image 2.1 — edit instruction",
      "flags": {},
      "mode": 0,
      "properties": {
        "Node name for S&R": "TextEncodeQwenImage21"
      }
    },
    {
      "id": 6,
      "type": "KSampler",
      "pos": [
        930,
        40
      ],
      "size": [
        330,
        300
      ],
      "order": 6,
      "inputs": [
        {
          "name": "model",
          "type": "MODEL",
          "link": 1
        },
        {
          "name": "positive",
          "type": "CONDITIONING",
          "link": 6
        },
        {
          "name": "negative",
          "type": "CONDITIONING",
          "link": 7
        },
        {
          "name": "latent_image",
          "type": "LATENT",
          "link": 8
        }
      ],
      "outputs": [
        {
          "name": "LATENT",
          "type": "LATENT",
          "links": [
            9
          ]
        }
      ],
      "widgets_values": [
        42,
        "randomize",
        4,
        1.0,
        "euler",
        "simple",
        1.0
      ],
      "title": "KSampler — 4 steps / cfg 1.0 (fixed)",
      "flags": {},
      "mode": 0,
      "properties": {
        "Node name for S&R": "KSampler"
      }
    },
    {
      "id": 7,
      "type": "VAEDecode",
      "pos": [
        1330,
        40
      ],
      "size": [
        210,
        60
      ],
      "order": 7,
      "inputs": [
        {
          "name": "samples",
          "type": "LATENT",
          "link": 9
        },
        {
          "name": "vae",
          "type": "VAE",
          "link": 4
        }
      ],
      "outputs": [
        {
          "name": "IMAGE",
          "type": "IMAGE",
          "links": [
            10
          ]
        }
      ],
      "widgets_values": [],
      "flags": {},
      "mode": 0,
      "properties": {
        "Node name for S&R": "VAEDecode"
      }
    },
    {
      "id": 8,
      "type": "SaveImage",
      "pos": [
        1330,
        150
      ],
      "size": [
        330,
        300
      ],
      "order": 8,
      "inputs": [
        {
          "name": "images",
          "type": "IMAGE",
          "link": 10
        }
      ],
      "outputs": [],
      "widgets_values": [
        "qwen21_turbo_edit"
      ],
      "flags": {},
      "mode": 0,
      "properties": {
        "Node name for S&R": "SaveImage"
      }
    },
    {
      "id": 10,
      "type": "MarkdownNote",
      "pos": [
        430,
        430
      ],
      "size": [
        440,
        260
      ],
      "order": 9,
      "inputs": [],
      "outputs": [],
      "widgets_values": [
        "## Qwen-Image-2.1 Viggle Turbo — Image Edit\n1. LoadImage に編集したい画像を入れる（これが image_1 = 編集対象）\n2. TextEncodeQwenImage21 の prompt に編集指示を書く（参照画像は <image1> <image2> と呼ぶ）\n3. KSampler は固定: steps 4 / cfg 1.0 / euler / simple / denoise 1.0（上げると焼けます）\n4. resolution 1024 = 総画素数の目安。元画像の比率は維持される。0 で元サイズ\n出力は /workspace/output に保存されます。"
      ],
      "title": "使い方",
      "flags": {},
      "mode": 0,
      "properties": {
        "Node name for S&R": "MarkdownNote"
      }
    }
  ],
  "links": [
    [
      1,
      1,
      0,
      6,
      0,
      "MODEL"
    ],
    [
      2,
      2,
      0,
      5,
      0,
      "CLIP"
    ],
    [
      3,
      3,
      0,
      5,
      1,
      "VAE"
    ],
    [
      4,
      3,
      0,
      7,
      1,
      "VAE"
    ],
    [
      5,
      4,
      0,
      5,
      2,
      "IMAGE"
    ],
    [
      6,
      5,
      0,
      6,
      1,
      "CONDITIONING"
    ],
    [
      7,
      5,
      1,
      6,
      2,
      "CONDITIONING"
    ],
    [
      8,
      5,
      2,
      6,
      3,
      "LATENT"
    ],
    [
      9,
      6,
      0,
      7,
      0,
      "LATENT"
    ],
    [
      10,
      7,
      0,
      8,
      0,
      "IMAGE"
    ]
  ],
  "groups": [],
  "config": {},
  "extra": {
    "ds": {
      "scale": 0.8,
      "offset": [
        0,
        0
      ]
    }
  },
  "version": 0.4
}
WORKFLOW_EOF
cat > user/default/workflows/qwen21_turbo_edit_2ref.json <<'WORKFLOW_EOF'
{
  "id": "qwen21-turbo-edit-2ref",
  "revision": 0,
  "last_node_id": 10,
  "last_link_id": 11,
  "nodes": [
    {
      "id": 1,
      "type": "UnetLoaderGGUF",
      "pos": [
        40,
        40
      ],
      "size": [
        330,
        60
      ],
      "order": 0,
      "inputs": [],
      "outputs": [
        {
          "name": "MODEL",
          "type": "MODEL",
          "links": [
            1
          ]
        }
      ],
      "widgets_values": [
        "qwen_image_2.1_turbo_Q6_K.gguf"
      ],
      "title": "Unet Loader (GGUF) — Turbo",
      "flags": {},
      "mode": 0,
      "properties": {
        "Node name for S&R": "UnetLoaderGGUF"
      }
    },
    {
      "id": 2,
      "type": "CLIPLoader",
      "pos": [
        40,
        140
      ],
      "size": [
        330,
        110
      ],
      "order": 1,
      "inputs": [],
      "outputs": [
        {
          "name": "CLIP",
          "type": "CLIP",
          "links": [
            2
          ]
        }
      ],
      "widgets_values": [
        "qwen3vl_8b_int8_convrot.safetensors",
        "qwen_image",
        "default"
      ],
      "title": "Load CLIP — Qwen3-VL 8B int8",
      "flags": {},
      "mode": 0,
      "properties": {
        "Node name for S&R": "CLIPLoader"
      }
    },
    {
      "id": 3,
      "type": "VAELoader",
      "pos": [
        40,
        290
      ],
      "size": [
        330,
        60
      ],
      "order": 2,
      "inputs": [],
      "outputs": [
        {
          "name": "VAE",
          "type": "VAE",
          "links": [
            3,
            4
          ]
        }
      ],
      "widgets_values": [
        "qwen_image_2.1_vae_bf16.safetensors"
      ],
      "flags": {},
      "mode": 0,
      "properties": {
        "Node name for S&R": "VAELoader"
      }
    },
    {
      "id": 4,
      "type": "LoadImage",
      "pos": [
        40,
        400
      ],
      "size": [
        330,
        380
      ],
      "order": 3,
      "inputs": [],
      "outputs": [
        {
          "name": "IMAGE",
          "type": "IMAGE",
          "links": [
            5
          ]
        },
        {
          "name": "MASK",
          "type": "MASK",
          "links": null
        }
      ],
      "widgets_values": [
        "example.png",
        "image"
      ],
      "title": "Load Image — edit target (image_1)",
      "flags": {},
      "mode": 0,
      "properties": {
        "Node name for S&R": "LoadImage"
      }
    },
    {
      "id": 5,
      "type": "TextEncodeQwenImage21",
      "pos": [
        430,
        40
      ],
      "size": [
        440,
        340
      ],
      "order": 5,
      "inputs": [
        {
          "name": "clip",
          "type": "CLIP",
          "link": 2
        },
        {
          "name": "vae",
          "type": "VAE",
          "link": 3
        },
        {
          "name": "images.image_1",
          "shape": 7,
          "type": "IMAGE",
          "link": 5
        },
        {
          "name": "images.image_2",
          "shape": 7,
          "type": "IMAGE",
          "link": 6
        }
      ],
      "outputs": [
        {
          "name": "positive",
          "type": "CONDITIONING",
          "links": [
            7
          ]
        },
        {
          "name": "negative",
          "type": "CONDITIONING",
          "links": [
            8
          ]
        },
        {
          "name": "latent",
          "type": "LATENT",
          "links": [
            9
          ]
        }
      ],
      "widgets_values": [
        "Change the background to a rainy cyberpunk street at night, keeping the person's face, pose and clothes unchanged.",
        "",
        1024
      ],
      "title": "Text Encode Qwen Image 2.1 — edit instruction",
      "flags": {},
      "mode": 0,
      "properties": {
        "Node name for S&R": "TextEncodeQwenImage21"
      }
    },
    {
      "id": 6,
      "type": "KSampler",
      "pos": [
        930,
        40
      ],
      "size": [
        330,
        300
      ],
      "order": 6,
      "inputs": [
        {
          "name": "model",
          "type": "MODEL",
          "link": 1
        },
        {
          "name": "positive",
          "type": "CONDITIONING",
          "link": 7
        },
        {
          "name": "negative",
          "type": "CONDITIONING",
          "link": 8
        },
        {
          "name": "latent_image",
          "type": "LATENT",
          "link": 9
        }
      ],
      "outputs": [
        {
          "name": "LATENT",
          "type": "LATENT",
          "links": [
            10
          ]
        }
      ],
      "widgets_values": [
        42,
        "randomize",
        4,
        1.0,
        "euler",
        "simple",
        1.0
      ],
      "title": "KSampler — 4 steps / cfg 1.0 (fixed)",
      "flags": {},
      "mode": 0,
      "properties": {
        "Node name for S&R": "KSampler"
      }
    },
    {
      "id": 7,
      "type": "VAEDecode",
      "pos": [
        1330,
        40
      ],
      "size": [
        210,
        60
      ],
      "order": 7,
      "inputs": [
        {
          "name": "samples",
          "type": "LATENT",
          "link": 10
        },
        {
          "name": "vae",
          "type": "VAE",
          "link": 4
        }
      ],
      "outputs": [
        {
          "name": "IMAGE",
          "type": "IMAGE",
          "links": [
            11
          ]
        }
      ],
      "widgets_values": [],
      "flags": {},
      "mode": 0,
      "properties": {
        "Node name for S&R": "VAEDecode"
      }
    },
    {
      "id": 8,
      "type": "SaveImage",
      "pos": [
        1330,
        150
      ],
      "size": [
        330,
        300
      ],
      "order": 8,
      "inputs": [
        {
          "name": "images",
          "type": "IMAGE",
          "link": 11
        }
      ],
      "outputs": [],
      "widgets_values": [
        "qwen21_turbo_edit"
      ],
      "flags": {},
      "mode": 0,
      "properties": {
        "Node name for S&R": "SaveImage"
      }
    },
    {
      "id": 9,
      "type": "LoadImage",
      "pos": [
        40,
        830
      ],
      "size": [
        330,
        380
      ],
      "order": 4,
      "inputs": [],
      "outputs": [
        {
          "name": "IMAGE",
          "type": "IMAGE",
          "links": [
            6
          ]
        },
        {
          "name": "MASK",
          "type": "MASK",
          "links": null
        }
      ],
      "widgets_values": [
        "example_ref.png",
        "image"
      ],
      "title": "Load Image — reference (image_2)",
      "flags": {},
      "mode": 0,
      "properties": {
        "Node name for S&R": "LoadImage"
      }
    },
    {
      "id": 10,
      "type": "MarkdownNote",
      "pos": [
        430,
        430
      ],
      "size": [
        440,
        260
      ],
      "order": 9,
      "inputs": [],
      "outputs": [],
      "widgets_values": [
        "## Qwen-Image-2.1 Viggle Turbo — Image Edit\n1. LoadImage に編集したい画像を入れる（これが image_1 = 編集対象）\n2. TextEncodeQwenImage21 の prompt に編集指示を書く（参照画像は <image1> <image2> と呼ぶ）\n3. KSampler は固定: steps 4 / cfg 1.0 / euler / simple / denoise 1.0（上げると焼けます）\n4. resolution 1024 = 総画素数の目安。元画像の比率は維持される。0 で元サイズ\n出力は /workspace/output に保存されます。"
      ],
      "title": "使い方",
      "flags": {},
      "mode": 0,
      "properties": {
        "Node name for S&R": "MarkdownNote"
      }
    }
  ],
  "links": [
    [
      1,
      1,
      0,
      6,
      0,
      "MODEL"
    ],
    [
      2,
      2,
      0,
      5,
      0,
      "CLIP"
    ],
    [
      3,
      3,
      0,
      5,
      1,
      "VAE"
    ],
    [
      4,
      3,
      0,
      7,
      1,
      "VAE"
    ],
    [
      5,
      4,
      0,
      5,
      2,
      "IMAGE"
    ],
    [
      6,
      9,
      0,
      5,
      3,
      "IMAGE"
    ],
    [
      7,
      5,
      0,
      6,
      1,
      "CONDITIONING"
    ],
    [
      8,
      5,
      1,
      6,
      2,
      "CONDITIONING"
    ],
    [
      9,
      5,
      2,
      6,
      3,
      "LATENT"
    ],
    [
      10,
      6,
      0,
      7,
      0,
      "LATENT"
    ],
    [
      11,
      7,
      0,
      8,
      0,
      "IMAGE"
    ]
  ],
  "groups": [],
  "config": {},
  "extra": {
    "ds": {
      "scale": 0.8,
      "offset": [
        0,
        0
      ]
    }
  },
  "version": 0.4
}
WORKFLOW_EOF
cat > user/default/workflows/qwen_image_2_1_turbo_image_edit_2048x2048.json <<'WORKFLOW_EOF'
{
  "id": "88b993ac-a0f4-4e43-801f-da8a5a060722",
  "revision": 0,
  "last_node_id": 92,
  "last_link_id": 192,
  "nodes": [
    {
      "id": 8,
      "type": "VAEDecode",
      "pos": [
        1522.863522962869,
        301.6497714348519
      ],
      "size": [
        225,
        46
      ],
      "flags": {},
      "order": 15,
      "mode": 0,
      "inputs": [
        {
          "name": "samples",
          "type": "LATENT",
          "link": 178
        },
        {
          "name": "vae",
          "type": "VAE",
          "link": 76
        }
      ],
      "outputs": [
        {
          "name": "IMAGE",
          "type": "IMAGE",
          "slot_index": 0,
          "links": [
            101
          ]
        }
      ],
      "properties": {
        "Node name for S&R": "VAEDecode",
        "cnr_id": "comfy-core",
        "ver": "0.3.33"
      }
    },
    {
      "id": 37,
      "type": "UNETLoader",
      "pos": [
        185.27693819380838,
        44.26968414916068
      ],
      "size": [
        305.3782043457031,
        82
      ],
      "flags": {},
      "order": 0,
      "mode": 0,
      "inputs": [],
      "outputs": [
        {
          "name": "MODEL",
          "type": "MODEL",
          "slot_index": 0,
          "links": [
            160
          ]
        }
      ],
      "properties": {
        "Node name for S&R": "UNETLoader",
        "cnr_id": "comfy-core",
        "ver": "0.3.33",
        "models": [
          {
            "name": "qwen_image_2.1_int8_convrot.safetensors",
            "url": "https://huggingface.co/Comfy-Org/Qwen-Image-2.1/resolve/main/diffusion_models/qwen_image_2.1_int8_convrot.safetensors",
            "directory": "diffusion_models"
          }
        ]
      },
      "widgets_values": [
        "qwen_image_2.1_int8_convrot.safetensors",
        "default"
      ],
      "widgets_values_named": {
        "unet_name": "qwen_image_2.1_int8_convrot.safetensors",
        "weight_dtype": "default"
      },
      "color": "#323",
      "bgcolor": "#535"
    },
    {
      "id": 38,
      "type": "CLIPLoader",
      "pos": [
        77.76108300474493,
        220.44320157234893
      ],
      "size": [
        301.3524169921875,
        106
      ],
      "flags": {},
      "order": 1,
      "mode": 0,
      "inputs": [],
      "outputs": [
        {
          "name": "CLIP",
          "type": "CLIP",
          "slot_index": 0,
          "links": [
            182
          ]
        }
      ],
      "properties": {
        "Node name for S&R": "CLIPLoader",
        "cnr_id": "comfy-core",
        "ver": "0.3.33",
        "models": [
          {
            "name": "qwen3vl_8b_int8_convrot.safetensors",
            "url": "https://huggingface.co/Comfy-Org/Qwen-Image-2.1/resolve/main/text_encoders/qwen3vl_8b_int8_convrot.safetensors",
            "directory": "text_encoders"
          }
        ]
      },
      "widgets_values": [
        "qwen3vl_8b_int8_convrot.safetensors",
        "qwen_image",
        "default"
      ],
      "widgets_values_named": {
        "clip_name": "qwen3vl_8b_int8_convrot.safetensors",
        "type": "qwen_image",
        "device": "default"
      },
      "color": "#432",
      "bgcolor": "#653"
    },
    {
      "id": 62,
      "type": "EmptyLatentImage",
      "pos": [
        887.1315791180087,
        583.0298587205432
      ],
      "size": [
        274.7672706150911,
        106
      ],
      "flags": {},
      "order": 12,
      "mode": 0,
      "inputs": [
        {
          "name": "width",
          "type": "INT",
          "widget": {
            "name": "width"
          },
          "link": 190
        },
        {
          "name": "height",
          "type": "INT",
          "widget": {
            "name": "height"
          },
          "link": 191
        }
      ],
      "outputs": [
        {
          "name": "LATENT",
          "type": "LATENT",
          "links": [
            167
          ]
        }
      ],
      "properties": {
        "Node name for S&R": "EmptyLatentImage",
        "cnr_id": "comfy-core",
        "ver": "0.26.0"
      },
      "widgets_values": [
        512,
        512,
        1
      ],
      "widgets_values_named": {
        "width": 512,
        "height": 512,
        "batch_size": 1
      }
    },
    {
      "id": 56,
      "type": "SaveImage",
      "pos": [
        1782.5909076726493,
        301.6497714348519
      ],
      "size": [
        640.4938261201098,
        592.0854268955046
      ],
      "flags": {},
      "order": 16,
      "mode": 0,
      "inputs": [
        {
          "name": "images",
          "type": "IMAGE",
          "link": 101
        }
      ],
      "outputs": [
        {
          "name": "images",
          "type": "IMAGE",
          "links": null
        }
      ],
      "properties": {
        "cnr_id": "comfy-core",
        "ver": "0.3.75"
      },
      "widgets_values": [
        "Image%date:yyyy-MM-dd_hhmmss%"
      ],
      "widgets_values_named": {
        "filename_prefix": "Image%date:yyyy-MM-dd_hhmmss%"
      }
    },
    {
      "id": 55,
      "type": "MarkdownNote",
      "pos": [
        -448.35001302754995,
        -71.09826473603846
      ],
      "size": [
        446.5927533972422,
        514.062500526828
      ],
      "flags": {},
      "order": 2,
      "mode": 0,
      "inputs": [],
      "outputs": [],
      "properties": {},
      "widgets_values": [
        "## models\n\n- diffusion_models\n  - [qwen_image_2.1_int8_convrot.safetensors](https://huggingface.co/Comfy-Org/Qwen-Image-2.1/blob/main/diffusion_models/qwen_image_2.1_int8_convrot.safetensors) (7.26 GB)\n- loras\n  - [qwen_image_2.1_turbo_lora_avg_rank_178_bf16.safetensors](https://huggingface.co/Comfy-Org/Qwen-Image-2.1/blob/main/loras/qwen_image_2.1_turbo_lora_avg_rank_178_bf16.safetensors) (913 MB)\n- text_encoders\n  - [qwen3vl_8b_int8_convrot.safetensors](https://huggingface.co/Comfy-Org/Qwen-Image-2.1/blob/main/text_encoders/qwen3vl_8b_int8_convrot.safetensors) (9.35 GB)\n- vae\n  - [qwen_image_2.1_vae_bf16.safetensors](https://huggingface.co/Comfy-Org/Qwen-Image-2.1/blob/main/vae/qwen_image_2.1_vae_bf16.safetensors) (676 MB)\n\n```text\n📂ComfyUI/\n└── 📂models/\n    ├── 📂diffusion_models/\n    │   └── qwen_image_2.1_int8_convrot.safetensors\n    ├── 📂loras/\n    │   └── qwen_image_2.1_turbo_lora_avg_rank_178_bf16.safetensors\n    ├── 📂text_encoders/\n    │   └── qwen3vl_8b_int8_convrot.safetensors\n    └── 📂vae/\n        └── qwen_image_2.1_vae_bf16.safetensors\n```\n\n## guide\n\n- [日本語](https://comfyui.nomadoor.net/ja/basic-workflows/qwen-image-2-1/)\n- [English](https://comfyui.nomadoor.net/en/basic-workflows/qwen-image-2-1/)\n- [中文](https://comfyui.nomadoor.net/zh/basic-workflows/qwen-image-2-1/)"
      ],
      "widgets_values_named": {
        "text": "## models\n\n- diffusion_models\n  - [qwen_image_2.1_int8_convrot.safetensors](https://huggingface.co/Comfy-Org/Qwen-Image-2.1/blob/main/diffusion_models/qwen_image_2.1_int8_convrot.safetensors) (7.26 GB)\n- loras\n  - [qwen_image_2.1_turbo_lora_avg_rank_178_bf16.safetensors](https://huggingface.co/Comfy-Org/Qwen-Image-2.1/blob/main/loras/qwen_image_2.1_turbo_lora_avg_rank_178_bf16.safetensors) (913 MB)\n- text_encoders\n  - [qwen3vl_8b_int8_convrot.safetensors](https://huggingface.co/Comfy-Org/Qwen-Image-2.1/blob/main/text_encoders/qwen3vl_8b_int8_convrot.safetensors) (9.35 GB)\n- vae\n  - [qwen_image_2.1_vae_bf16.safetensors](https://huggingface.co/Comfy-Org/Qwen-Image-2.1/blob/main/vae/qwen_image_2.1_vae_bf16.safetensors) (676 MB)\n\n```text\n📂ComfyUI/\n└── 📂models/\n    ├── 📂diffusion_models/\n    │   └── qwen_image_2.1_int8_convrot.safetensors\n    ├── 📂loras/\n    │   └── qwen_image_2.1_turbo_lora_avg_rank_178_bf16.safetensors\n    ├── 📂text_encoders/\n    │   └── qwen3vl_8b_int8_convrot.safetensors\n    └── 📂vae/\n        └── qwen_image_2.1_vae_bf16.safetensors\n```\n\n## guide\n\n- [日本語](https://comfyui.nomadoor.net/ja/basic-workflows/qwen-image-2-1/)\n- [English](https://comfyui.nomadoor.net/en/basic-workflows/qwen-image-2-1/)\n- [中文](https://comfyui.nomadoor.net/zh/basic-workflows/qwen-image-2-1/)"
      },
      "color": "#323",
      "bgcolor": "#535"
    },
    {
      "id": 39,
      "type": "VAELoader",
      "pos": [
        77.76108300474493,
        393.43104205301273
      ],
      "size": [
        301.3524169921875,
        58
      ],
      "flags": {},
      "order": 3,
      "mode": 0,
      "inputs": [],
      "outputs": [
        {
          "name": "VAE",
          "type": "VAE",
          "slot_index": 0,
          "links": [
            76,
            187
          ]
        }
      ],
      "properties": {
        "Node name for S&R": "VAELoader",
        "cnr_id": "comfy-core",
        "ver": "0.3.33",
        "models": [
          {
            "name": "qwen_image_2.1_vae_bf16.safetensors",
            "url": "https://huggingface.co/Comfy-Org/Qwen-Image-2.1/resolve/main/vae/qwen_image_2.1_vae_bf16.safetensors",
            "directory": "vae"
          }
        ]
      },
      "widgets_values": [
        "qwen_image_2.1_vae_bf16.safetensors"
      ],
      "widgets_values_named": {
        "vae_name": "qwen_image_2.1_vae_bf16.safetensors"
      },
      "color": "#322",
      "bgcolor": "#533"
    },
    {
      "id": 73,
      "type": "LoraLoaderModelOnly",
      "pos": [
        530.8613497334037,
        44.26968414916068
      ],
      "size": [
        305.3782043457031,
        82
      ],
      "flags": {},
      "order": 8,
      "mode": 0,
      "inputs": [
        {
          "name": "model",
          "type": "MODEL",
          "link": 160
        }
      ],
      "outputs": [
        {
          "name": "MODEL",
          "type": "MODEL",
          "links": [
            168
          ]
        }
      ],
      "properties": {
        "Node name for S&R": "LoraLoaderModelOnly",
        "cnr_id": "comfy-core",
        "models": [
          {
            "name": "qwen_image_2.1_turbo_lora_avg_rank_178_bf16.safetensors",
            "url": "https://huggingface.co/Comfy-Org/Qwen-Image-2.1/resolve/main/loras/qwen_image_2.1_turbo_lora_avg_rank_178_bf16.safetensors",
            "directory": "loras"
          }
        ]
      },
      "widgets_values": [
        "qwen_image_2.1_turbo_lora_avg_rank_178_bf16.safetensors",
        1
      ],
      "widgets_values_named": {
        "lora_name": "qwen_image_2.1_turbo_lora_avg_rank_178_bf16.safetensors",
        "strength_model": 1
      },
      "color": "#323",
      "bgcolor": "#535"
    },
    {
      "id": 75,
      "type": "SamplerCustomAdvanced",
      "pos": [
        1235.0022008427766,
        301.64977143485197
      ],
      "size": [
        253.133937410312,
        106
      ],
      "flags": {},
      "order": 14,
      "mode": 0,
      "inputs": [
        {
          "name": "noise",
          "type": "NOISE",
          "link": 162
        },
        {
          "name": "guider",
          "type": "GUIDER",
          "link": 164
        },
        {
          "name": "sampler",
          "type": "SAMPLER",
          "link": 165
        },
        {
          "name": "sigmas",
          "type": "SIGMAS",
          "link": 177
        },
        {
          "name": "latent_image",
          "type": "LATENT",
          "link": 167
        }
      ],
      "outputs": [
        {
          "name": "output",
          "type": "LATENT",
          "links": [
            178
          ]
        },
        {
          "name": "denoised_output",
          "type": "LATENT",
          "links": []
        }
      ],
      "properties": {
        "Node name for S&R": "SamplerCustomAdvanced",
        "cnr_id": "comfy-core"
      }
    },
    {
      "id": 76,
      "type": "RandomNoise",
      "pos": [
        884.3888257748025,
        44.26968414916068
      ],
      "size": [
        274.7672706150911,
        82
      ],
      "flags": {},
      "order": 4,
      "mode": 0,
      "inputs": [],
      "outputs": [
        {
          "name": "NOISE",
          "type": "NOISE",
          "links": [
            162
          ]
        }
      ],
      "properties": {
        "Node name for S&R": "RandomNoise",
        "cnr_id": "comfy-core"
      },
      "widgets_values": [
        1234,
        "fixed"
      ],
      "widgets_values_named": {
        "noise_seed": 1234,
        "control_after_generate": "fixed"
      }
    },
    {
      "id": 78,
      "type": "BasicGuider",
      "pos": [
        884.3888257748025,
        199.9438419188056
      ],
      "size": [
        274.7672706150911,
        46
      ],
      "flags": {},
      "order": 13,
      "mode": 0,
      "inputs": [
        {
          "name": "model",
          "type": "MODEL",
          "link": 168
        },
        {
          "name": "conditioning",
          "type": "CONDITIONING",
          "link": 183
        }
      ],
      "outputs": [
        {
          "name": "GUIDER",
          "type": "GUIDER",
          "links": [
            164
          ]
        }
      ],
      "properties": {
        "Node name for S&R": "BasicGuider",
        "cnr_id": "comfy-core"
      }
    },
    {
      "id": 79,
      "type": "KSamplerSelect",
      "pos": [
        884.3888257748025,
        319.6179996884507
      ],
      "size": [
        274.7672706150911,
        58
      ],
      "flags": {},
      "order": 5,
      "mode": 0,
      "inputs": [],
      "outputs": [
        {
          "name": "SAMPLER",
          "type": "SAMPLER",
          "links": [
            165
          ]
        }
      ],
      "properties": {
        "Node name for S&R": "KSamplerSelect",
        "cnr_id": "comfy-core"
      },
      "widgets_values": [
        "euler"
      ],
      "widgets_values_named": {
        "sampler_name": "euler"
      }
    },
    {
      "id": 80,
      "type": "ManualSigmas",
      "pos": [
        884.3888257748025,
        451.2921574580959
      ],
      "size": [
        274.7672706150911,
        58
      ],
      "flags": {},
      "order": 6,
      "mode": 0,
      "inputs": [],
      "outputs": [
        {
          "name": "SIGMAS",
          "type": "SIGMAS",
          "links": [
            177
          ]
        }
      ],
      "properties": {
        "Node name for S&R": "ManualSigmas",
        "cnr_id": "comfy-core"
      },
      "widgets_values": [
        "1.0, 0.978453, 0.95418, 0.926626, 0.89508, 0.845148, 0.704534, 0.414568, 0.0"
      ],
      "widgets_values_named": {
        "sigmas": "1.0, 0.978453, 0.95418, 0.926626, 0.89508, 0.845148, 0.704534, 0.414568, 0.0"
      }
    },
    {
      "id": 88,
      "type": "TextEncodeQwenImage21",
      "pos": [
        417.72124908088233,
        220.44320157234893
      ],
      "size": [
        418.5183049982245,
        266
      ],
      "flags": {},
      "order": 11,
      "mode": 0,
      "inputs": [
        {
          "name": "clip",
          "type": "CLIP",
          "link": 182
        },
        {
          "name": "images.image_1",
          "shape": 7,
          "type": "IMAGE",
          "link": 192
        },
        {
          "name": "images.image_2",
          "shape": 7,
          "type": "IMAGE",
          "link": null
        },
        {
          "name": "images.image_3",
          "shape": 7,
          "type": "IMAGE",
          "link": null
        },
        {
          "name": "vae",
          "shape": 7,
          "type": "VAE",
          "link": 187
        }
      ],
      "outputs": [
        {
          "name": "positive",
          "type": "CONDITIONING",
          "links": [
            183
          ]
        },
        {
          "name": "negative",
          "type": "CONDITIONING",
          "links": null
        },
        {
          "name": "latent",
          "type": "LATENT",
          "links": null
        }
      ],
      "properties": {
        "Node name for S&R": "TextEncodeQwenImage21",
        "cnr_id": "comfy-core"
      },
      "widgets_values": [
        "",
        "",
        0
      ],
      "widgets_values_named": {
        "prompt": "s",
        "negative_prompt": "",
        "resolution": 0
      }
    },
    {
      "id": 89,
      "type": "LoadImage",
      "pos": [
        -445.47966332434834,
        606.6237182455733
      ],
      "size": [
        523.5197171826428,
        500.54000580850084
      ],
      "flags": {},
      "order": 7,
      "mode": 0,
      "inputs": [],
      "outputs": [
        {
          "name": "IMAGE",
          "type": "IMAGE",
          "links": [
            188
          ]
        },
        {
          "name": "MASK",
          "type": "MASK",
          "links": []
        }
      ],
      "properties": {
        "Node name for S&R": "LoadImage",
        "cnr_id": "comfy-core"
      },
      "widgets_values": [
        "wp-content-uploads-2019-06_sasahara001.jpg",
        "image"
      ],
      "widgets_values_named": {
        "image": "wp-content-uploads-2019-06_sasahara001.jpg",
        "upload": "image"
      }
    },
    {
      "id": 90,
      "type": "ResizeImageMaskNode",
      "pos": [
        109.11349999693243,
        606.6237182455733
      ],
      "size": [
        270,
        154
      ],
      "flags": {},
      "order": 9,
      "mode": 0,
      "inputs": [
        {
          "name": "input",
          "type": "IMAGE,MASK",
          "link": 188
        }
      ],
      "outputs": [
        {
          "name": "resized",
          "type": "IMAGE",
          "links": [
            189,
            192
          ]
        }
      ],
      "properties": {
        "Node name for S&R": "ResizeImageMaskNode",
        "cnr_id": "comfy-core"
      },
      "widgets_values": [
        "scale dimensions",
        2048,
        2048,
        "center",
        "bicubic"
      ],
      "widgets_values_named": {
        "resize_type": "scale dimensions",
        "resize_type.width": 2048,
        "resize_type.height": 2048,
        "resize_type.crop": "center",
        "scale_method": "bicubic"
      }
    },
    {
      "id": 91,
      "type": "GetImageSize",
      "pos": [
        611.2395540791068,
        606.6237182455733
      ],
      "size": [
        225,
        136
      ],
      "flags": {},
      "order": 10,
      "mode": 0,
      "inputs": [
        {
          "name": "image",
          "type": "IMAGE",
          "link": 189
        }
      ],
      "outputs": [
        {
          "name": "width",
          "type": "INT",
          "links": [
            190
          ]
        },
        {
          "name": "height",
          "type": "INT",
          "links": [
            191
          ]
        },
        {
          "name": "batch_size",
          "type": "INT",
          "links": []
        }
      ],
      "properties": {
        "Node name for S&R": "GetImageSize",
        "cnr_id": "comfy-core"
      }
    }
  ],
  "links": [
    [
      76,
      39,
      0,
      8,
      1,
      "VAE"
    ],
    [
      101,
      8,
      0,
      56,
      0,
      "IMAGE"
    ],
    [
      160,
      37,
      0,
      73,
      0,
      "MODEL"
    ],
    [
      162,
      76,
      0,
      75,
      0,
      "NOISE"
    ],
    [
      164,
      78,
      0,
      75,
      1,
      "GUIDER"
    ],
    [
      165,
      79,
      0,
      75,
      2,
      "SAMPLER"
    ],
    [
      167,
      62,
      0,
      75,
      4,
      "LATENT"
    ],
    [
      168,
      73,
      0,
      78,
      0,
      "MODEL"
    ],
    [
      177,
      80,
      0,
      75,
      3,
      "SIGMAS"
    ],
    [
      178,
      75,
      0,
      8,
      0,
      "LATENT"
    ],
    [
      183,
      88,
      0,
      78,
      1,
      "CONDITIONING"
    ],
    [
      189,
      90,
      0,
      91,
      0,
      "IMAGE"
    ],
    [
      190,
      91,
      0,
      62,
      0,
      "INT"
    ],
    [
      191,
      91,
      1,
      62,
      1,
      "INT"
    ],
    [
      182,
      38,
      0,
      88,
      0,
      "CLIP"
    ],
    [
      192,
      90,
      0,
      88,
      1,
      "IMAGE"
    ],
    [
      188,
      89,
      0,
      90,
      0,
      "IMAGE"
    ],
    [
      187,
      39,
      0,
      88,
      4,
      "VAE"
    ]
  ],
  "groups": [],
  "config": {},
  "extra": {
    "ds": {
      "scale": 0.8390545288824038,
      "offset": [
        482.4165353103352,
        -120.97832729115922
      ]
    },
    "frontendVersion": "1.59.1",
    "VHS_latentpreview": false,
    "VHS_latentpreviewrate": 0,
    "VHS_MetadataImage": true,
    "VHS_KeepIntermediate": true,
    "linearData": {
      "inputs": [
        [
          "88b993ac-a0f4-4e43-801f-da8a5a060722:89:image",
          "image"
        ],
        [
          "88b993ac-a0f4-4e43-801f-da8a5a060722:88:prompt",
          "prompt"
        ]
      ],
      "outputs": [
        "56"
      ]
    }
  },
  "version": 0.4
}
WORKFLOW_EOF
cat > user/default/workflows/archforge_moss_turbo.json <<'WORKFLOW_EOF'
{
 "id": "archforge-moss-turbo-clean",
 "revision": 0,
 "last_node_id": 3,
 "last_link_id": 2,
 "nodes": [
  {
   "id": 1,
   "type": "ArchForgeNode",
   "pos": [
    420,
    80
   ],
   "size": [
    420,
    336
   ],
   "flags": {},
   "order": 1,
   "mode": 0,
   "inputs": [
    {
     "localized_name": "input_image",
     "name": "input_image",
     "type": "IMAGE",
     "link": 2
    },
    {
     "localized_name": "checkpoint_name",
     "name": "checkpoint_name",
     "type": "COMBO",
     "widget": {
      "name": "checkpoint_name"
     },
     "link": null
    },
    {
     "localized_name": "lora_name_1",
     "name": "lora_name_1",
     "type": "COMBO",
     "widget": {
      "name": "lora_name_1"
     },
     "link": null
    },
    {
     "localized_name": "lora_strength_1_model",
     "name": "lora_strength_1_model",
     "type": "FLOAT",
     "widget": {
      "name": "lora_strength_1_model"
     },
     "link": null
    },
    {
     "localized_name": "lora_strength_1_clip",
     "name": "lora_strength_1_clip",
     "type": "FLOAT",
     "widget": {
      "name": "lora_strength_1_clip"
     },
     "link": null
    },
    {
     "localized_name": "lora_name_2",
     "name": "lora_name_2",
     "type": "COMBO",
     "widget": {
      "name": "lora_name_2"
     },
     "link": null
    },
    {
     "localized_name": "lora_strength_2_model",
     "name": "lora_strength_2_model",
     "type": "FLOAT",
     "widget": {
      "name": "lora_strength_2_model"
     },
     "link": null
    },
    {
     "localized_name": "lora_strength_2_clip",
     "name": "lora_strength_2_clip",
     "type": "FLOAT",
     "widget": {
      "name": "lora_strength_2_clip"
     },
     "link": null
    },
    {
     "localized_name": "lora_name_3",
     "name": "lora_name_3",
     "type": "COMBO",
     "widget": {
      "name": "lora_name_3"
     },
     "link": null
    },
    {
     "localized_name": "lora_strength_3_model",
     "name": "lora_strength_3_model",
     "type": "FLOAT",
     "widget": {
      "name": "lora_strength_3_model"
     },
     "link": null
    },
    {
     "localized_name": "lora_strength_3_clip",
     "name": "lora_strength_3_clip",
     "type": "FLOAT",
     "widget": {
      "name": "lora_strength_3_clip"
     },
     "link": null
    },
    {
     "localized_name": "positive_prompt",
     "name": "positive_prompt",
     "type": "STRING",
     "widget": {
      "name": "positive_prompt"
     },
     "link": null
    },
    {
     "localized_name": "negative_prompt",
     "name": "negative_prompt",
     "type": "STRING",
     "widget": {
      "name": "negative_prompt"
     },
     "link": null
    },
    {
     "localized_name": "canny_controlnet",
     "name": "canny_controlnet",
     "type": "COMBO",
     "widget": {
      "name": "canny_controlnet"
     },
     "link": null
    },
    {
     "localized_name": "canny_strength",
     "name": "canny_strength",
     "type": "FLOAT",
     "widget": {
      "name": "canny_strength"
     },
     "link": null
    },
    {
     "localized_name": "canny_start",
     "name": "canny_start",
     "type": "FLOAT",
     "widget": {
      "name": "canny_start"
     },
     "link": null
    },
    {
     "localized_name": "canny_end",
     "name": "canny_end",
     "type": "FLOAT",
     "widget": {
      "name": "canny_end"
     },
     "link": null
    },
    {
     "localized_name": "depth_controlnet",
     "name": "depth_controlnet",
     "type": "COMBO",
     "widget": {
      "name": "depth_controlnet"
     },
     "link": null
    },
    {
     "localized_name": "depth_strength",
     "name": "depth_strength",
     "type": "FLOAT",
     "widget": {
      "name": "depth_strength"
     },
     "link": null
    },
    {
     "localized_name": "depth_start",
     "name": "depth_start",
     "type": "FLOAT",
     "widget": {
      "name": "depth_start"
     },
     "link": null
    },
    {
     "localized_name": "depth_end",
     "name": "depth_end",
     "type": "FLOAT",
     "widget": {
      "name": "depth_end"
     },
     "link": null
    },
    {
     "localized_name": "depth_resolution",
     "name": "depth_resolution",
     "type": "INT",
     "widget": {
      "name": "depth_resolution"
     },
     "link": null
    },
    {
     "localized_name": "upscale_model",
     "name": "upscale_model",
     "type": "COMBO",
     "widget": {
      "name": "upscale_model"
     },
     "link": null
    },
    {
     "localized_name": "sharpen_radius",
     "name": "sharpen_radius",
     "type": "INT",
     "widget": {
      "name": "sharpen_radius"
     },
     "link": null
    },
    {
     "localized_name": "sharpen_sigma",
     "name": "sharpen_sigma",
     "type": "FLOAT",
     "widget": {
      "name": "sharpen_sigma"
     },
     "link": null
    },
    {
     "localized_name": "sharpen_alpha",
     "name": "sharpen_alpha",
     "type": "FLOAT",
     "widget": {
      "name": "sharpen_alpha"
     },
     "link": null
    },
    {
     "localized_name": "canny_enable_threshold",
     "name": "canny_enable_threshold",
     "type": "BOOLEAN",
     "widget": {
      "name": "canny_enable_threshold"
     },
     "link": null
    },
    {
     "localized_name": "canny_threshold_low",
     "name": "canny_threshold_low",
     "type": "FLOAT",
     "widget": {
      "name": "canny_threshold_low"
     },
     "link": null
    },
    {
     "localized_name": "canny_threshold_high",
     "name": "canny_threshold_high",
     "type": "FLOAT",
     "widget": {
      "name": "canny_threshold_high"
     },
     "link": null
    },
    {
     "localized_name": "seed",
     "name": "seed",
     "type": "INT",
     "widget": {
      "name": "seed"
     },
     "link": null
    },
    {
     "localized_name": "steps",
     "name": "steps",
     "type": "INT",
     "widget": {
      "name": "steps"
     },
     "link": null
    },
    {
     "localized_name": "cfg",
     "name": "cfg",
     "type": "FLOAT",
     "widget": {
      "name": "cfg"
     },
     "link": null
    },
    {
     "localized_name": "sampler_name",
     "name": "sampler_name",
     "type": "COMBO",
     "widget": {
      "name": "sampler_name"
     },
     "link": null
    },
    {
     "localized_name": "scheduler",
     "name": "scheduler",
     "type": "COMBO",
     "widget": {
      "name": "scheduler"
     },
     "link": null
    },
    {
     "localized_name": "start_at_step",
     "name": "start_at_step",
     "type": "INT",
     "widget": {
      "name": "start_at_step"
     },
     "link": null
    },
    {
     "localized_name": "end_at_step",
     "name": "end_at_step",
     "type": "INT",
     "widget": {
      "name": "end_at_step"
     },
     "link": null
    },
    {
     "localized_name": "enable_perspective_correction",
     "name": "enable_perspective_correction",
     "type": "BOOLEAN",
     "widget": {
      "name": "enable_perspective_correction"
     },
     "link": null
    },
    {
     "localized_name": "perspective_strength",
     "name": "perspective_strength",
     "type": "FLOAT",
     "widget": {
      "name": "perspective_strength"
     },
     "link": null
    },
    {
     "localized_name": "perspective_auto_crop",
     "name": "perspective_auto_crop",
     "type": "BOOLEAN",
     "widget": {
      "name": "perspective_auto_crop"
     },
     "link": null
    },
    {
     "localized_name": "depth_midas_a",
     "name": "depth_midas_a",
     "type": "FLOAT",
     "widget": {
      "name": "depth_midas_a"
     },
     "link": null
    },
    {
     "localized_name": "depth_midas_bg_threshold",
     "name": "depth_midas_bg_threshold",
     "type": "FLOAT",
     "widget": {
      "name": "depth_midas_bg_threshold"
     },
     "link": null
    },
    {
     "localized_name": "enable_ssao",
     "name": "enable_ssao",
     "type": "BOOLEAN",
     "widget": {
      "name": "enable_ssao"
     },
     "link": null
    },
    {
     "localized_name": "ssao_resolution",
     "name": "ssao_resolution",
     "type": "INT",
     "widget": {
      "name": "ssao_resolution"
     },
     "link": null
    },
    {
     "localized_name": "ssao_strength",
     "name": "ssao_strength",
     "type": "FLOAT",
     "widget": {
      "name": "ssao_strength"
     },
     "link": null
    },
    {
     "localized_name": "ssao_radius",
     "name": "ssao_radius",
     "type": "FLOAT",
     "widget": {
      "name": "ssao_radius"
     },
     "link": null
    },
    {
     "localized_name": "ssao_blur",
     "name": "ssao_blur",
     "type": "FLOAT",
     "widget": {
      "name": "ssao_blur"
     },
     "link": null
    },
    {
     "localized_name": "ssao_specular_threshold",
     "name": "ssao_specular_threshold",
     "type": "INT",
     "widget": {
      "name": "ssao_specular_threshold"
     },
     "link": null
    },
    {
     "localized_name": "ssao_enable_specular",
     "name": "ssao_enable_specular",
     "type": "BOOLEAN",
     "widget": {
      "name": "ssao_enable_specular"
     },
     "link": null
    },
    {
     "localized_name": "ssao_tile_size",
     "name": "ssao_tile_size",
     "type": "INT",
     "widget": {
      "name": "ssao_tile_size"
     },
     "link": null
    },
    {
     "localized_name": "ssao_blend_factor",
     "name": "ssao_blend_factor",
     "type": "FLOAT",
     "widget": {
      "name": "ssao_blend_factor"
     },
     "link": null
    },
    {
     "localized_name": "ssao_blend_mode",
     "name": "ssao_blend_mode",
     "type": "COMBO",
     "widget": {
      "name": "ssao_blend_mode"
     },
     "link": null
    },
    {
     "localized_name": "enable_lucy",
     "name": "enable_lucy",
     "type": "BOOLEAN",
     "widget": {
      "name": "enable_lucy"
     },
     "link": null
    },
    {
     "localized_name": "lucy_iterations",
     "name": "lucy_iterations",
     "type": "INT",
     "widget": {
      "name": "lucy_iterations"
     },
     "link": null
    },
    {
     "localized_name": "lucy_kernel_size",
     "name": "lucy_kernel_size",
     "type": "INT",
     "widget": {
      "name": "lucy_kernel_size"
     },
     "link": null
    },
    {
     "localized_name": "enable_final_sharpen",
     "name": "enable_final_sharpen",
     "type": "BOOLEAN",
     "widget": {
      "name": "enable_final_sharpen"
     },
     "link": null
    },
    {
     "localized_name": "vae_name",
     "name": "vae_name",
     "type": "COMBO",
     "widget": {
      "name": "vae_name"
     },
     "link": null
    },
    {
     "localized_name": "workflow",
     "name": "workflow",
     "type": "COMBO",
     "widget": {
      "name": "workflow"
     },
     "link": null
    },
    {
     "localized_name": "lora_name_4",
     "name": "lora_name_4",
     "type": "COMBO",
     "widget": {
      "name": "lora_name_4"
     },
     "link": null
    },
    {
     "localized_name": "lora_strength_4_model",
     "name": "lora_strength_4_model",
     "type": "FLOAT",
     "widget": {
      "name": "lora_strength_4_model"
     },
     "link": null
    },
    {
     "localized_name": "lora_strength_4_clip",
     "name": "lora_strength_4_clip",
     "type": "FLOAT",
     "widget": {
      "name": "lora_strength_4_clip"
     },
     "link": null
    },
    {
     "localized_name": "moss_unet_name",
     "name": "moss_unet_name",
     "type": "COMBO",
     "widget": {
      "name": "moss_unet_name"
     },
     "link": null
    },
    {
     "localized_name": "moss_clip_name",
     "name": "moss_clip_name",
     "type": "COMBO",
     "widget": {
      "name": "moss_clip_name"
     },
     "link": null
    },
    {
     "localized_name": "moss_vae_name",
     "name": "moss_vae_name",
     "type": "COMBO",
     "widget": {
      "name": "moss_vae_name"
     },
     "link": null
    },
    {
     "localized_name": "moss_depth_lora",
     "name": "moss_depth_lora",
     "type": "COMBO",
     "widget": {
      "name": "moss_depth_lora"
     },
     "link": null
    },
    {
     "localized_name": "moss_canny_lora",
     "name": "moss_canny_lora",
     "type": "COMBO",
     "widget": {
      "name": "moss_canny_lora"
     },
     "link": null
    },
    {
     "localized_name": "keep_artifacts",
     "name": "keep_artifacts",
     "type": "BOOLEAN",
     "widget": {
      "name": "keep_artifacts"
     },
     "link": null
    },
    {
     "localized_name": "moss_canny_low",
     "name": "moss_canny_low",
     "type": "INT",
     "widget": {
      "name": "moss_canny_low"
     },
     "link": null
    },
    {
     "localized_name": "moss_canny_high",
     "name": "moss_canny_high",
     "type": "INT",
     "widget": {
      "name": "moss_canny_high"
     },
     "link": null
    },
    {
     "localized_name": "moss_canny_resolution",
     "name": "moss_canny_resolution",
     "type": "INT",
     "widget": {
      "name": "moss_canny_resolution"
     },
     "link": null
    },
    {
     "localized_name": "moss_leftover_noise_handoff",
     "name": "moss_leftover_noise_handoff",
     "type": "BOOLEAN",
     "widget": {
      "name": "moss_leftover_noise_handoff"
     },
     "link": null
    },
    {
     "localized_name": "npu upscaler",
     "name": "npu upscaler",
     "type": "BOOLEAN",
     "widget": {
      "name": "npu upscaler"
     },
     "link": null
    }
   ],
   "outputs": [
    {
     "localized_name": "upscaled_image",
     "name": "upscaled_image",
     "type": "IMAGE",
     "links": [
      1
     ]
    }
   ],
   "properties": {
    "Node name for S&R": "ArchForgeNode"
   },
   "widgets_values": [
    "realisticFreedomSFW_ophelia.safetensors",
    "None",
    0.5,
    0.5,
    "None",
    0.5,
    0.5,
    "None",
    0.6,
    0.6,
    "Photorealistic architectural photograph of a futuristic city scene, preserve the original composition and camera perspective, detailed building materials, realistic lighting and atmosphere, sharp details, high dynamic range, professional architectural photography",
    "anime, illustration, painting, concept art, 3d render, CGI, game asset, distorted geometry, warped buildings, blurry, low resolution, noisy, text, logos, watermark, signature",
    "controlnet-canny-sdxl.safetensors",
    0.6,
    0.2,
    0.8,
    "diffusers_xl_depth_full.safetensors",
    0.6,
    0.2,
    0.7,
    1024,
    "4xLocalSRPhoto_PULSE-96x12.safetensors",
    3,
    3.0,
    0.1,
    true,
    0.2,
    0.8,
    568887131263256,
    "randomize",
    24,
    1.0,
    "euler_ancestral",
    "simple",
    8,
    20,
    false,
    0.8,
    true,
    6.283185307179586,
    0.4,
    true,
    512,
    0.4,
    30.0,
    5.0,
    200,
    true,
    1,
    0.25,
    "multiply",
    true,
    2,
    3,
    false,
    "flux2-vae_small.safetensors",
    "MOSS",
    "None",
    0.5,
    0.5,
    "juggernaut_moss_turbo_v1_int8_convrot.safetensors",
    "qwen3.5_9b_w4a8_gptq.safetensors",
    "flux2-vae_small.safetensors",
    "moss_image_sft_depth_control_lora.safetensors",
    "moss_image_sft_canny_control_lora.safetensors",
    false,
    120,
    220,
    1024,
    false,
    true,
    ""
   ]
  },
  {
   "id": 2,
   "type": "SaveImage",
   "pos": [
    920,
    80
   ],
   "size": [
    320,
    270
   ],
   "flags": {},
   "order": 2,
   "mode": 0,
   "inputs": [
    {
     "localized_name": "images",
     "name": "images",
     "type": "IMAGE",
     "link": 1
    }
   ],
   "outputs": [],
   "properties": {
    "Node name for S&R": "SaveImage"
   },
   "widgets_values": [
    "archforge-moss"
   ]
  },
  {
   "id": 3,
   "type": "LoadImage",
   "pos": [
    40,
    80
   ],
   "size": [
    320,
    320
   ],
   "flags": {},
   "order": 0,
   "mode": 0,
   "inputs": [],
   "outputs": [
    {
     "localized_name": "IMAGE",
     "name": "IMAGE",
     "type": "IMAGE",
     "links": [
      2
     ]
    },
    {
     "localized_name": "MASK",
     "name": "MASK",
     "type": "MASK",
     "links": null
    }
   ],
   "properties": {
    "Node name for S&R": "LoadImage"
   },
   "widgets_values": [
    "archforge-test-input.png",
    "image"
   ]
  }
 ],
 "links": [
  [
   1,
   1,
   0,
   2,
   0,
   "IMAGE"
  ],
  [
   2,
   3,
   0,
   1,
   0,
   "IMAGE"
  ]
 ],
 "groups": [],
 "config": {},
 "extra": {
  "ds": {
   "scale": 0.9,
   "offset": [
    0,
    0
   ]
  }
 },
 "version": 0.4
}
WORKFLOW_EOF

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
