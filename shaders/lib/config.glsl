#ifndef LT_CONFIG
#define LT_CONFIG
#define LT_GI_RAYS 2 // [0 2 4]
#define LT_CLOUD_STEPS 6 // [3 4 6 8 10]
#define LT_WATER_STEPS 12 // [0 6 12 18 24]
#define LT_NIGHT_FOG 0.35 // [0.0 0.1 0.2 0.25 0.3 0.35 0.4 0.5 0.6 0.75 0.9 1.0]
#define LT_INDIRECT 1.0 // [0.0 0.5 0.75 1.0 1.25 1.5]
#define LT_DOF
#define LT_APERTURE 1.0 // [0.35 0.5 0.75 1.0 1.25 1.5 2.0]
#define LT_FOCUS_SPEED 1.0 // [0.5 0.75 1.0 1.5 2.0]
#define LT_FOCUS_DISTANCE 0.0 // [0.0 1.0 2.0 3.0 5.0 8.0 12.0 24.0 48.0 128.0]
#define LT_ADAPTATION 1.0 // [0.0 0.5 0.75 1.0 1.25 1.5 2.0]
#define LT_EXPOSURE 1.0 // [0.65 0.8 0.9 1.0 1.1 1.25 1.5]
#define LT_LENS_DROPS 1.0 // [0.0 0.25 0.5 0.75 1.0 1.25 1.5]
#define LT_GLOW 1.0 // [0.0 0.5 0.75 1.0 1.25 1.5]
#define LT_RAIN_LIGHT 1.0 // [0.5 0.75 1.0 1.25 1.5]
#define LT_HARDWARE 1.0 // [0.5 0.75 1.0 1.25 1.5]
#define LT_CONTACT 1.0 // [0.0 0.5 0.75 1.0 1.25 1.5]
#define LT_POINT_LIGHTS 1.0 // [0.0 0.5 0.75 1.0 1.25 1.5]
#define LT_LAMP_HALO 1.0 // [0.0 0.5 0.75 1.0 1.25 1.5]
#define LT_LEAF_WIND 1.0 // [0.0 0.5 0.75 1.0 1.25 1.5]
#define LT_GROUND_FILTER 1.0 // [0.0 0.5 0.75 1.0 1.25 1.5]
//#define LT_BLOCK_SHADOWS
#define LT_REFLECT
#define LT_TEMPORAL
const int shadowMapResolution = 2048; // [1024 1536 2048 3072 4096]
const float shadowDistance = 96.0; // [64.0 80.0 96.0 128.0]
const float sunPathRotation = -28.0;
const float shadowIntervalSize = 2.0;
const int noiseTextureResolution = 256;
#endif
