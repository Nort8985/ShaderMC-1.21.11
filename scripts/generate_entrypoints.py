#!/usr/bin/env python3
"""
Generates clean, explicit GLSL shader entrypoints for all three Minecraft
dimensions (`world0` Overworld/default, `world-1` Nether, `world1` The End).
"""

import os

DIMENSIONS = [
    ("world0", "DIMENSION_OVERWORLD"),
    ("world-1", "DIMENSION_NETHER"),
    ("world1", "DIMENSION_END"),
]

OPAQUE_GBUFFERS = [
    ("gbuffers_basic", "GBUF_MODE_BASIC", "0,1,2,3"),
    ("gbuffers_textured", "GBUF_MODE_TEXTURED", "0,1,2,3"),
    ("gbuffers_textured_lit", "GBUF_MODE_TEXTURED", "0,1,2,3"),
    ("gbuffers_skybasic", "GBUF_MODE_SKYBASIC", "0"),
    ("gbuffers_skytextured", "GBUF_MODE_SKYTEXTURED", "0"),
    ("gbuffers_terrain", "GBUF_MODE_TERRAIN", "0,1,2,3"),
    ("gbuffers_damagedblock", "GBUF_MODE_DAMAGED", "0"),
    ("gbuffers_block", "GBUF_MODE_BLOCK", "0,1,2,3"),
    ("gbuffers_beaconbeam", "GBUF_MODE_BEACON", "0,1,2,3"),
    ("gbuffers_entities", "GBUF_MODE_ENTITIES", "0,1,2,3"),
    ("gbuffers_armor_glint", "GBUF_MODE_GLINT", "3"),
    ("gbuffers_spidereyes", "GBUF_MODE_SPIDEREYES", "3"),
    ("gbuffers_hand", "GBUF_MODE_HAND", "0,1,2,3"),
]

TRANSLUCENT_GBUFFERS = [
    ("gbuffers_water", "TRANS_MODE_WATER", "0"),
    ("gbuffers_entities_translucent", "TRANS_MODE_ENTITIES", "0,2"),
    ("gbuffers_block_translucent", "TRANS_MODE_BLOCK", "0,2"),
    ("gbuffers_particles", "TRANS_MODE_PARTICLES", "0"),
    ("gbuffers_weather", "TRANS_MODE_WEATHER", "0"),
    ("gbuffers_hand_water", "TRANS_MODE_HAND_WATER", "0"),
]

COMPOSITES = [
    ("deferred", "/program/deferred.glsl", "0,4"),
    ("composite", "/program/composite_volumetrics.glsl", "0"),
    ("composite1", "/program/composite_taa.glsl", "0,6"),
    ("composite2", "/program/composite_bloom1.glsl", "5"),
    ("composite3", "/program/composite_bloom2.glsl", "5"),
    ("final", "/program/final.glsl", None),
]


def write_text(path: str, content: str) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(content)


def main() -> None:
    repo_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    shaders_dir = os.path.join(repo_root, "shaders")
    count = 0

    for folder, dim_macro in DIMENSIONS:
        dim_dir = os.path.join(shaders_dir, folder)
        os.makedirs(dim_dir, exist_ok=True)

        # 1. Shadow Pass + 3D Voxelizer
        write_text(
            os.path.join(dim_dir, "shadow.vsh"),
            f"""#if defined IRIS_FEATURE_CUSTOM_IMAGES && defined IRIS_FEATURE_COMPUTE_SHADERS
#version 430 compatibility
#else
#version 330 compatibility
#endif
#define {dim_macro}
#define STAGE_VERTEX
#include "/program/shadow.glsl"
""",
        )
        write_text(
            os.path.join(dim_dir, "shadow.fsh"),
            f"""#if defined IRIS_FEATURE_CUSTOM_IMAGES && defined IRIS_FEATURE_COMPUTE_SHADERS
#version 430 compatibility
#else
#version 330 compatibility
#endif
/* RENDERTARGETS: 0 */
#define {dim_macro}
#define STAGE_FRAGMENT
#include "/program/shadow.glsl"
""",
        )
        count += 2

        # 2. Dual-Bounce 3D Compute Voxel Floodfill
        for pass_idx, name in [(0, "shadowcomp.csh"), (1, "shadowcomp1.csh")]:
            write_text(
                os.path.join(dim_dir, name),
                f"""#version 430 compatibility
const ivec3 workGroups = ivec3(16, 16, 16);
#define {dim_macro}
#define FLOODFILL_PASS {pass_idx}
#include "/program/shadowcomp.glsl"
""",
            )
            count += 1

        # 3. Opaque & Special G-Buffers
        for prog_name, mode_macro, rts in OPAQUE_GBUFFERS:
            write_text(
                os.path.join(dim_dir, f"{prog_name}.vsh"),
                f"""#version 330 compatibility
#define {dim_macro}
#define {mode_macro}
#define STAGE_VERTEX
#include "/program/gbuffers_opaque.glsl"
""",
            )
            write_text(
                os.path.join(dim_dir, f"{prog_name}.fsh"),
                f"""#version 330 compatibility
/* RENDERTARGETS: {rts} */
#define {dim_macro}
#define {mode_macro}
#define STAGE_FRAGMENT
#include "/program/gbuffers_opaque.glsl"
""",
            )
            count += 2

        # 4. Post-Deferred Translucent G-Buffers
        for prog_name, mode_macro, rts in TRANSLUCENT_GBUFFERS:
            write_text(
                os.path.join(dim_dir, f"{prog_name}.vsh"),
                f"""#version 330 compatibility
#define {dim_macro}
#define {mode_macro}
#define STAGE_VERTEX
#include "/program/gbuffers_translucent.glsl"
""",
            )
            write_text(
                os.path.join(dim_dir, f"{prog_name}.fsh"),
                f"""#version 330 compatibility
/* RENDERTARGETS: {rts} */
#define {dim_macro}
#define {mode_macro}
#define STAGE_FRAGMENT
#include "/program/gbuffers_translucent.glsl"
""",
            )
            count += 2

        # 5. Deferred, Composite & Final Passes
        for prog_name, inc_path, rts in COMPOSITES:
            write_text(
                os.path.join(dim_dir, f"{prog_name}.vsh"),
                f"""#version 330 compatibility
#define {dim_macro}
#define STAGE_VERTEX
#include "{inc_path}"
""",
            )
            rt_line = f"/* RENDERTARGETS: {rts} */\n" if rts is not None else ""
            write_text(
                os.path.join(dim_dir, f"{prog_name}.fsh"),
                f"""#version 330 compatibility
{rt_line}#define {dim_macro}
#define STAGE_FRAGMENT
#include "{inc_path}"
""",
            )
            count += 2

    print(f"Generated {count} shader entrypoint files across {len(DIMENSIONS)} dimensions.")


if __name__ == "__main__":
    main()
