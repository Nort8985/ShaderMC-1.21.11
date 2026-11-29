#if defined IRIS_FEATURE_CUSTOM_IMAGES && defined IRIS_FEATURE_COMPUTE_SHADERS
#version 430 compatibility
#else
#version 330 compatibility
#endif
#define DIMENSION_OVERWORLD
#define STAGE_VERTEX
#include "/program/shadow.glsl"
