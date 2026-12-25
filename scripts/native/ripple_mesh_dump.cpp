// 给 scripts/reader-ripple-turn-check.mjs 用：按命令行给的一帧水波建出三张网格，以 JSON 打印。
#include <cstdio>
#include <cstdlib>
#include <string>

#include "ripple_mesh.h"

namespace {

void Print(const char *name, const reader_native::RippleMesh &mesh, bool last)
{
    std::printf("\"%s\":{\"positions\":[", name);
    for (size_t i = 0; i < mesh.positions.size(); i++) {
        std::printf("%s%.4f,%.4f", i ? "," : "", mesh.positions[i].x, mesh.positions[i].y);
    }
    std::printf("],\"sources\":[");
    for (size_t i = 0; i < mesh.sources.size(); i++) {
        std::printf("%s%.4f,%.4f", i ? "," : "", mesh.sources[i].x, mesh.sources[i].y);
    }
    std::printf("],\"colors\":[");
    for (size_t i = 0; i < mesh.colors.size(); i++) std::printf("%s%u", i ? "," : "", mesh.colors[i]);
    std::printf("],\"indices\":[");
    for (size_t i = 0; i < mesh.indices.size(); i++) std::printf("%s%u", i ? "," : "", mesh.indices[i]);
    std::printf("]}%s", last ? "" : ",");
}

}  // namespace

// 参数每八个一组：宽 高 密度 圆心x 圆心y 半径 波纹高低 深色；每组输出一行。
int main(int argc, char **argv)
{
    for (int at = 1; at + 7 < argc; at += 8) {
        reader_native::RippleWave wave;
        wave.width = std::strtof(argv[at], nullptr);
        wave.height = std::strtof(argv[at + 1], nullptr);
        wave.density = std::strtof(argv[at + 2], nullptr);
        wave.originX = std::strtof(argv[at + 3], nullptr);
        wave.originY = std::strtof(argv[at + 4], nullptr);
        wave.radius = std::strtof(argv[at + 5], nullptr);
        wave.strength = std::strtof(argv[at + 6], nullptr);
        wave.dark = std::atoi(argv[at + 7]) != 0;
        const reader_native::RippleMeshBuilder builder(wave);
        reader_native::RippleMesh mesh;
        std::printf("{\"covered\":%s,", builder.Covered() ? "true" : "false");
        builder.BuildOld(mesh);
        Print("old", mesh, false);
        builder.BuildNew(mesh);
        Print("new", mesh, false);
        builder.BuildLight(mesh);
        Print("light", mesh, true);
        std::printf("}\n");
    }
    return 0;
}
