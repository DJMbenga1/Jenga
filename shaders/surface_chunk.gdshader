shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Pieces that have come out of walls, floors and columns. See Fracture.chunk_mesh().
#define CHUNK
#include "surface.gdshaderinc"
