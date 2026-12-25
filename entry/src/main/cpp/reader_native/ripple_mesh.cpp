#include "ripple_mesh.h"

#include <algorithm>
#include <cmath>
#include <cstddef>

namespace reader_native {
namespace {

constexpr float kPi = 3.14159265358979f;
/** 波长、前沿宽度、余波衰减的距离（vp）。 */
constexpr float kWavelength = 66;
constexpr float kLead = 20;
constexpr float kDecay = 112;
/** 坡度的整体系数，与文字顺坡面偏开多少（vp）。 */
constexpr float kSlope = 11;
constexpr float kRefraction = 4.1f;
/** 波纹起作用的范围：波前往外 kOuter，往里 kInner，最后 kInnerFade 渐隐到平。 */
constexpr float kOuter = 46;
constexpr float kInner = 330;
constexpr float kInnerFade = 60;
/** 两页交接处的中线在波前外多远，以及半宽。 */
constexpr float kSeam = 7;
constexpr float kSeamHalf = 5;
/** 圆心附近坡度收到 0，水面才是光滑的。 */
constexpr float kCalmCenter = 30;
constexpr int kMinColumns = 24;
constexpr int kMaxColumns = 240;

float Smooth(float from, float to, float value)
{
    const float t = std::clamp((value - from) / (to - from), 0.0f, 1.0f);
    return t * t * (3 - 2 * t);
}

uint32_t Argb(float alpha, uint32_t red, uint32_t green, uint32_t blue)
{
    const uint32_t a = static_cast<uint32_t>(std::lround(std::clamp(alpha, 0.0f, 1.0f) * 255));
    return a << 24 | red << 16 | green << 8 | blue;
}

}  // namespace

void RippleMesh::Clear()
{
    positions.clear();
    sources.clear();
    colors.clear();
    indices.clear();
}

RippleMeshBuilder::RippleMeshBuilder(const RippleWave &wave) : wave_(wave)
{
    wave_.density = std::max(wave.density, 0.01f);
    width_ = std::max(wave.width, 1.0f) / wave_.density;
    height_ = std::max(wave.height, 1.0f) / wave_.density;
    originX_ = std::clamp(wave.originX / wave_.density, 0.0f, width_);
    originY_ = std::clamp(wave.originY / wave_.density, 0.0f, height_);
    front_ = std::max(wave.radius, 0.0f) / wave_.density;
    const float farX = std::max(originX_, width_ - originX_);
    const float farY = std::max(originY_, height_ - originY_);
    covered_ = front_ + kSeam - kSeamHalf >= std::hypot(farX, farY);

    // 交接处与波前最陡，环要密；余波平缓，隔 7vp 一圈（一个波长九圈多）就够圆滑。
    static constexpr float kNear[] = {kOuter, 36, 28, 22, 17, 12, 9.5f, 7, 4.5f, 2, -1, -5};
    for (const float offset : kNear) {
        if (offset == kSeam + kSeamHalf) newStart_ = rings_.size();
        if (offset == kSeam - kSeamHalf) oldEnd_ = rings_.size() + 1;
        rings_.push_back(std::max(front_ + offset, 0.0f));
    }
    for (float offset = -12; offset > -kInner; offset -= 7) {
        if (front_ + offset <= 0) break;
        rings_.push_back(front_ + offset);
    }
    rings_.push_back(std::max(front_ - kInner, 0.0f));
}

float RippleMeshBuilder::SlopeAt(float radius) const
{
    const float d = radius - front_;
    if (d >= kOuter || d <= -kInner) return 0;
    const float k = 2 * kPi / kWavelength;
    float envelope;
    float change;
    if (d > 0) {
        envelope = std::exp(-d * d / (kLead * kLead));
        change = -2 * d / (kLead * kLead) * envelope;
    } else {
        envelope = std::exp(d / kDecay);
        change = envelope / kDecay * Smooth(0, 12, -d);
    }
    const float edge = (1 - Smooth(kInner - kInnerFade, kInner, -d)) * (1 - Smooth(kOuter - 10, kOuter, d));
    return (change * std::cos(k * d) - envelope * k * std::sin(k * d)) * kSlope * wave_.strength * edge *
        Smooth(0, kCalmCenter, radius);
}

/** 从圆心沿这个方向走多远出页面（vp）。 */
float RippleMeshBuilder::ExitDistance(float dirX, float dirY) const
{
    float distance = 1e6f;
    if (dirX > 1e-5f) distance = std::min(distance, (width_ - originX_) / dirX);
    if (dirX < -1e-5f) distance = std::min(distance, -originX_ / dirX);
    if (dirY > 1e-5f) distance = std::min(distance, (height_ - originY_) / dirY);
    if (dirY < -1e-5f) distance = std::min(distance, -originY_ / dirY);
    return std::max(distance, 0.0f);
}

uint32_t RippleMeshBuilder::LightColor(float dirX, float dirY, float slope) const
{
    // 光从左上来；再加一份只看坡度的，圆的每一侧才都有亮边和暗边。
    const float lit = (dirX * 0.52f + dirY * 0.62f) * slope * 0.62f - slope * 0.5f;
    if (lit >= 0) {
        const float alpha = wave_.dark ? lit * 0.10f + lit * lit * 0.10f : lit * 0.62f + lit * lit * 0.35f;
        return wave_.dark ? Argb(std::min(alpha, 0.9f), 219, 247, 255) : Argb(std::min(alpha, 0.9f), 255, 255, 255);
    }
    return Argb(std::min(-lit * (wave_.dark ? 0.55f : 0.27f), 0.6f), 0, 0, 0);
}

void RippleMeshBuilder::BuildOld(RippleMesh &mesh) const
{
    mesh.Clear();
    if (!covered_) Build(Layer::kOld, 0, oldEnd_, false, mesh);
}

void RippleMeshBuilder::BuildNew(RippleMesh &mesh) const
{
    mesh.Clear();
    Build(Layer::kNew, newStart_, rings_.size() - 1, !covered_, mesh);
}

void RippleMeshBuilder::BuildLight(RippleMesh &mesh) const
{
    mesh.Clear();
    Build(Layer::kLight, 0, rings_.size() - 1, false, mesh);
}

/** 铺 firstRing 到 lastRing 这些环；closeCenter 时最里面那圈以内也填满。落在页面外的格子不铺。 */
void RippleMeshBuilder::Build(Layer layer, size_t firstRing, size_t lastRing, bool closeCenter,
    RippleMesh &mesh) const
{
    std::vector<float> radii(rings_.begin() + static_cast<std::ptrdiff_t>(firstRing),
        rings_.begin() + static_cast<std::ptrdiff_t>(lastRing) + 1);
    if (radii.empty() || radii.front() <= 0) return;
    const float outer = radii.front();
    if (closeCenter && radii.back() > 0) radii.push_back(0);
    // 弦与圆弧最多差 0.25vp，格子最宽 24vp。
    const float chord = std::min(24.0f, std::sqrt(2 * outer));
    const int columns = std::clamp(static_cast<int>(std::ceil(2 * kPi * outer / chord)), kMinColumns, kMaxColumns);
    const float margin = chord * 1.5f + kRefraction * 2;

    std::vector<RipplePoint> directions(static_cast<size_t>(columns));
    std::vector<float> exits(static_cast<size_t>(columns));
    for (int column = 0; column < columns; column++) {
        const float angle = 2 * kPi * static_cast<float>(column) / static_cast<float>(columns);
        directions[column] = {std::cos(angle), std::sin(angle)};
        exits[column] = ExitDistance(directions[column].x, directions[column].y) + margin;
    }
    // 每一格（column 到下一列）从哪一圈开始才进到页面里。
    const size_t count = radii.size();
    std::vector<size_t> starts(static_cast<size_t>(columns));
    for (int column = 0; column < columns; column++) {
        const float exit = std::max(exits[column], exits[(column + 1) % columns]);
        size_t start = 0;
        while (start + 1 < count && radii[start + 1] >= exit) start++;
        starts[column] = start;
    }
    std::vector<float> slopes(count);
    for (size_t ring = 0; ring < count; ring++) slopes[ring] = SlopeAt(radii[ring]);

    const float density = wave_.density;
    std::vector<int> bases(static_cast<size_t>(columns));
    for (int column = 0; column < columns; column++) {
        const size_t from = std::min(starts[column], starts[(column + columns - 1) % columns]);
        bases[column] = static_cast<int>(mesh.positions.size()) - static_cast<int>(from);
        const RipplePoint direction = directions[column];
        for (size_t ring = from; ring < count; ring++) {
            const float radius = radii[ring];
            mesh.positions.push_back({(originX_ + direction.x * radius) * density,
                (originY_ + direction.y * radius) * density});
            if (layer == Layer::kLight) {
                mesh.colors.push_back(LightColor(direction.x, direction.y, slopes[ring]));
                continue;
            }
            const float source = radius + slopes[ring] * kRefraction;
            mesh.sources.push_back({(originX_ + direction.x * source) * density,
                (originY_ + direction.y * source) * density});
            const float seam = layer == Layer::kNew ?
                1 - Smooth(-kSeamHalf, kSeamHalf, radius - front_ - kSeam) : 1;
            mesh.colors.push_back(Argb(seam, 255, 255, 255));
        }
    }
    for (int column = 0; column < columns; column++) {
        const int here = bases[column];
        const int next = bases[(column + 1) % columns];
        for (size_t ring = starts[column]; ring + 1 < count; ring++) {
            const int at = static_cast<int>(ring);
            if (radii[ring] <= radii[ring + 1]) continue;
            const uint16_t quad[] = {static_cast<uint16_t>(here + at), static_cast<uint16_t>(next + at),
                static_cast<uint16_t>(next + at + 1), static_cast<uint16_t>(here + at + 1)};
            mesh.indices.insert(mesh.indices.end(), {quad[0], quad[1], quad[2], quad[0], quad[2], quad[3]});
        }
    }
}

}  // namespace reader_native
