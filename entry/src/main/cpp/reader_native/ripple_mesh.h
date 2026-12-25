#ifndef READER_NATIVE_RIPPLE_MESH_H
#define READER_NATIVE_RIPPLE_MESH_H

#include <cstdint>
#include <vector>

namespace reader_native {

/** 一帧水波。坐标都是画布像素；density 是每 vp 多少像素，波长、折射这些尺寸按 vp 定。 */
struct RippleWave {
    float width = 0;
    float height = 0;
    float density = 1;
    /** 水波从哪里荡开，落在页面外时按最近的页边算。 */
    float originX = 0;
    float originY = 0;
    /** 波前离圆心多远。 */
    float radius = 0;
    /** 波纹高低，0 为平静的水面，1 为正常高度。 */
    float strength = 0;
    bool dark = false;
};

struct RipplePoint {
    float x = 0;
    float y = 0;
};

/** 三角网格。sources 是每个顶点该取页面上哪一点（画布像素），colors 是未预乘的 ARGB。 */
struct RippleMesh {
    std::vector<RipplePoint> positions;
    std::vector<RipplePoint> sources;
    std::vector<uint32_t> colors;
    std::vector<uint16_t> indices;

    void Clear();
};

/**
 * 「水波」翻页的网格：以点按处为圆心的一圈圈环，顶点沿半径方向偏开就是水面的折射。水面高度只与离波前多远有关：
 * 前沿很陡，后面跟着几圈越来越浅的余波。环只铺在波纹起作用的那一带，再往里、往外页面都是平的。
 */
class RippleMeshBuilder {
public:
    explicit RippleMeshBuilder(const RippleWave &wave);

    /** 波前已经离开整页，原来那页一点也看不到了。 */
    bool Covered() const { return covered_; }

    /** 原来那页：只有波前外沿那一小圈需要折弯，其余由调用方整张平铺。 */
    void BuildOld(RippleMesh &mesh) const;
    /** 换上来的那页：圆内铺满，波前处由透明到不透明，与原来那页柔和交接。 */
    void BuildNew(RippleMesh &mesh) const;
    /** 水面的明暗：迎光坡叠白，背光坡叠黑。没有 sources。 */
    void BuildLight(RippleMesh &mesh) const;

    /** 离圆心 radius（vp）处的坡度（无量纲，正数朝外升高）。 */
    float SlopeAt(float radius) const;

private:
    enum class Layer { kOld, kNew, kLight };

    void Build(Layer layer, size_t firstRing, size_t lastRing, bool closeCenter, RippleMesh &mesh) const;
    uint32_t LightColor(float dirX, float dirY, float slope) const;
    float ExitDistance(float dirX, float dirY) const;

    RippleWave wave_;
    float width_ = 0;
    float height_ = 0;
    float originX_ = 0;
    float originY_ = 0;
    float front_ = 0;
    bool covered_ = false;
    /** 每圈的半径（vp），由外到内。 */
    std::vector<float> rings_;
    size_t oldEnd_ = 0;
    size_t newStart_ = 0;
};

}  // namespace reader_native

#endif  // READER_NATIVE_RIPPLE_MESH_H
