"""Build the clean Arch Forge MOSS Turbo workflows (UI + API format).

Based on ArchForge's examples/archforge-MOSS-turbo.json settings
(steps 24 / cfg 1 / euler_ancestral / simple, start 8 -> end 20), with:
- the author's personal LoRAs removed (all LoRA slots = None)
- the diffusion model switched to the int8_convrot file (the fp8_scaled
  file from the benchmark is very slow on Ampere/Turing GPUs)
- boolean widgets fixed (the example JSON stores numbers there)
- SSAO radius set to 30 px for the current WAS Node Suite semantics

Run: python build_archforge_workflow.py
Writes workflows/archforge_moss_turbo.json and
workflows/api/archforge_moss_turbo_api.json
"""
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))

PROMPT = (
    "Photorealistic architectural photograph of a futuristic city scene, "
    "preserve the original composition and camera perspective, detailed "
    "building materials, realistic lighting and atmosphere, sharp details, "
    "high dynamic range, professional architectural photography"
)
NEGATIVE = (
    "anime, illustration, painting, concept art, 3d render, CGI, game asset, "
    "distorted geometry, warped buildings, blurry, low resolution, noisy, "
    "text, logos, watermark, signature"
)

# Named ArchForgeNode inputs (API format). Widget order for the UI format
# follows INPUT_TYPES: required SPECS (minus the input_image socket), then
# the optional inputs, with control_after_generate after seed.
INPUTS = [
    ("checkpoint_name", "realisticFreedomSFW_ophelia.safetensors"),  # SDXL only, unused in MOSS mode
    ("lora_name_1", "None"),
    ("lora_strength_1_model", 0.5),
    ("lora_strength_1_clip", 0.5),
    ("lora_name_2", "None"),
    ("lora_strength_2_model", 0.5),
    ("lora_strength_2_clip", 0.5),
    ("lora_name_3", "None"),
    ("lora_strength_3_model", 0.6),
    ("lora_strength_3_clip", 0.6),
    ("positive_prompt", PROMPT),
    ("negative_prompt", NEGATIVE),
    ("canny_controlnet", "controlnet-canny-sdxl.safetensors"),  # SDXL only, unused
    ("canny_strength", 0.6),
    ("canny_start", 0.2),
    ("canny_end", 0.8),
    ("depth_controlnet", "diffusers_xl_depth_full.safetensors"),  # SDXL only, unused
    ("depth_strength", 0.6),
    ("depth_start", 0.2),
    ("depth_end", 0.7),
    ("depth_resolution", 1024),
    ("upscale_model", "4xLocalSRPhoto_PULSE-96x12.safetensors"),
    ("sharpen_radius", 3),
    ("sharpen_sigma", 3.0),
    ("sharpen_alpha", 0.1),
    ("canny_enable_threshold", True),
    ("canny_threshold_low", 0.2),
    ("canny_threshold_high", 0.8),
    ("seed", 568887131263256),
    ("steps", 24),
    ("cfg", 1.0),
    ("sampler_name", "euler_ancestral"),
    ("scheduler", "simple"),
    ("start_at_step", 8),
    ("end_at_step", 20),
    ("enable_perspective_correction", False),
    ("perspective_strength", 0.8),
    ("perspective_auto_crop", True),
    ("depth_midas_a", 6.283185307179586),
    ("depth_midas_bg_threshold", 0.4),
    ("enable_ssao", True),
    ("ssao_resolution", 512),
    ("ssao_strength", 0.4),
    ("ssao_radius", 30.0),
    ("ssao_blur", 5.0),
    ("ssao_specular_threshold", 200),
    ("ssao_enable_specular", True),
    ("ssao_tile_size", 1),
    ("ssao_blend_factor", 0.25),
    ("ssao_blend_mode", "multiply"),
    ("enable_lucy", True),
    ("lucy_iterations", 2),
    ("lucy_kernel_size", 3),
    ("enable_final_sharpen", False),
    # optional inputs
    ("vae_name", "flux2-vae_small.safetensors"),
    ("workflow", "MOSS"),
    ("lora_name_4", "None"),
    ("lora_strength_4_model", 0.5),
    ("lora_strength_4_clip", 0.5),
    ("moss_unet_name", "juggernaut_moss_turbo_v1_int8_convrot.safetensors"),
    ("moss_clip_name", "qwen3.5_9b_w4a8_gptq.safetensors"),
    ("moss_vae_name", "flux2-vae_small.safetensors"),
    ("moss_depth_lora", "moss_image_sft_depth_control_lora.safetensors"),
    ("moss_canny_lora", "moss_image_sft_canny_control_lora.safetensors"),
    ("keep_artifacts", False),
    ("moss_canny_low", 120),
    ("moss_canny_high", 220),
    ("moss_canny_resolution", 1024),
    ("moss_leftover_noise_handoff", False),
    ("npu upscaler", True),
]

WIDGET_TYPES = {
    "checkpoint_name": "COMBO", "lora_name_1": "COMBO", "lora_name_2": "COMBO",
    "lora_name_3": "COMBO", "lora_name_4": "COMBO",
    "positive_prompt": "STRING", "negative_prompt": "STRING",
    "canny_controlnet": "COMBO", "depth_controlnet": "COMBO",
    "upscale_model": "COMBO", "sampler_name": "COMBO", "scheduler": "COMBO",
    "ssao_blend_mode": "COMBO", "vae_name": "COMBO", "workflow": "COMBO",
    "moss_unet_name": "COMBO", "moss_clip_name": "COMBO",
    "moss_vae_name": "COMBO", "moss_depth_lora": "COMBO",
    "moss_canny_lora": "COMBO",
}


def widget_type(name, value):
    if name in WIDGET_TYPES:
        return WIDGET_TYPES[name]
    if isinstance(value, bool):
        return "BOOLEAN"
    if isinstance(value, int):
        return "INT"
    return "FLOAT"


def build_ui():
    values = []
    for name, value in INPUTS:
        values.append(value)
        if name == "seed":
            values.append("randomize")  # control_after_generate
    values.append("")  # trailing value present in the author's example

    arch_inputs = [{
        "localized_name": "input_image", "name": "input_image",
        "type": "IMAGE", "link": 2,
    }]
    for name, value in INPUTS:
        arch_inputs.append({
            "localized_name": name, "name": name,
            "type": widget_type(name, value),
            "widget": {"name": name}, "link": None,
        })

    return {
        "id": "archforge-moss-turbo-clean",
        "revision": 0,
        "last_node_id": 3,
        "last_link_id": 2,
        "nodes": [
            {
                "id": 1, "type": "ArchForgeNode",
                "pos": [420, 80], "size": [420, 336],
                "flags": {}, "order": 1, "mode": 0,
                "inputs": arch_inputs,
                "outputs": [{
                    "localized_name": "upscaled_image",
                    "name": "upscaled_image", "type": "IMAGE", "links": [1],
                }],
                "properties": {"Node name for S&R": "ArchForgeNode"},
                "widgets_values": values,
            },
            {
                "id": 2, "type": "SaveImage",
                "pos": [920, 80], "size": [320, 270],
                "flags": {}, "order": 2, "mode": 0,
                "inputs": [{
                    "localized_name": "images", "name": "images",
                    "type": "IMAGE", "link": 1,
                }],
                "outputs": [],
                "properties": {"Node name for S&R": "SaveImage"},
                "widgets_values": ["archforge-moss"],
            },
            {
                "id": 3, "type": "LoadImage",
                "pos": [40, 80], "size": [320, 320],
                "flags": {}, "order": 0, "mode": 0,
                "inputs": [],
                "outputs": [
                    {"localized_name": "IMAGE", "name": "IMAGE",
                     "type": "IMAGE", "links": [2]},
                    {"localized_name": "MASK", "name": "MASK",
                     "type": "MASK", "links": None},
                ],
                "properties": {"Node name for S&R": "LoadImage"},
                "widgets_values": ["archforge-test-input.png", "image"],
            },
        ],
        "links": [
            [1, 1, 0, 2, 0, "IMAGE"],
            [2, 3, 0, 1, 0, "IMAGE"],
        ],
        "groups": [],
        "config": {},
        "extra": {"ds": {"scale": 0.9, "offset": [0, 0]}},
        "version": 0.4,
    }


def build_api():
    arch = {"input_image": ["3", 0]}
    arch.update(dict(INPUTS))
    return {
        "1": {"class_type": "ArchForgeNode", "inputs": arch},
        "2": {"class_type": "SaveImage",
              "inputs": {"images": ["1", 0],
                         "filename_prefix": "archforge-moss"}},
        "3": {"class_type": "LoadImage",
              "inputs": {"image": "archforge-test-input.png"}},
    }


def main():
    ui_path = os.path.join(HERE, "workflows", "archforge_moss_turbo.json")
    api_path = os.path.join(HERE, "workflows", "api",
                            "archforge_moss_turbo_api.json")
    os.makedirs(os.path.dirname(api_path), exist_ok=True)
    with open(ui_path, "w") as f:
        json.dump(build_ui(), f, indent=1, ensure_ascii=False)
        f.write("\n")
    with open(api_path, "w") as f:
        json.dump(build_api(), f, indent=1, ensure_ascii=False)
        f.write("\n")
    print("wrote", ui_path)
    print("wrote", api_path)


if __name__ == "__main__":
    main()
