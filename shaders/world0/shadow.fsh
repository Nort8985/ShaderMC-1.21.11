#if defined IRIS_FEATURE_CUSTOM_IMAGES && defined IRIS_FEATURE_COMPUTE_SHADERS
#version 430 compatibility
#else
#version 330 compatibility
#endif
/* RENDERTARGETS: 0 */
#define DIMENSION_OVERWORLD
#define STAGE_FRAGMENT
#include "/program/shadow.glsl"
