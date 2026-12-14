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
