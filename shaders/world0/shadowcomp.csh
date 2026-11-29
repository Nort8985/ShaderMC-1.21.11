#version 430 compatibility
const ivec3 workGroups = ivec3(16, 16, 16);
#define DIMENSION_OVERWORLD
#define FLOODFILL_PASS 0
#include "/program/shadowcomp.glsl"
