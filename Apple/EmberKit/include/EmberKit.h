#pragma once

#include <cstdint>
#include <memory>
#include <string>
#include <vector>

namespace ek
{
struct FlameImpl;
struct RendererImpl;

enum class FlameParameter : int
{
	brightness,
	gamma,
	gammaThreshold,
	vibrancy,
	highlightPower,
	centerX,
	centerY,
	scale,
	zoom,
	rotate,
	quality,
	supersample,
	spatialFilterRadius,
	deMinRadius,
	deMaxRadius,
	deCurve
};

enum class RendererKind : int
{
	gpu,
	cpu
};

enum class GpuBackend : int
{
	openCL,
	metal
};

enum class RenderImpact : int
{
	accumOnly = 1,
	filterAndAccum = 2,
	keepIterating = 3,
	fullRender = 4
};

enum class XformField : int
{
	weight,
	colorIndex,
	colorSpeed,
	opacity,
	directColor
};

enum class AffineKind : int
{
	pre,
	post
};

enum class VariationKind : int
{
	pre,
	normal,
	post
};

struct Affine
{
	double a = 1;
	double b = 0;
	double c = 0;
	double d = 0;
	double e = 1;
	double f = 0;
};

struct VariationParam
{
	std::string name;
	double value = 0;
	double defaultValue = 0;
	double minimum = 0;
	double maximum = 0;
};

using VariationParamList = std::vector<VariationParam>;

struct VariationInfo
{
	std::string name;
	VariationKind kind = VariationKind::normal;
	double weight = 0;
	VariationParamList params;
};

using VariationInfoList = std::vector<VariationInfo>;
using XaosRow = std::vector<double>;

struct XformInfo
{
	bool isFinal = false;
	double weight = 0;
	double colorIndex = 0;
	double colorSpeed = 0;
	double opacity = 1;
	double directColor = 1;
	Affine pre;
	Affine post;
	VariationInfoList variations;
	XaosRow xaos;
};

using XformInfoList = std::vector<XformInfo>;

struct CatalogEntry
{
	std::string name;
	int paramCount = 0;
};

using CatalogEntryList = std::vector<CatalogEntry>;

using ColorList = std::vector<float>;
using CurvePoints = std::vector<double>;
using StringList = std::vector<std::string>;

struct PaletteInfo
{
	std::string name;
	ColorList colors;
};

using PaletteInfoList = std::vector<PaletteInfo>;

struct PaletteAdjustmentValues
{
	double hue = 0;
	double saturation = 0;
	double brightness = 0;
	double contrast = 0;
	int blur = 0;
	int frequency = 1;
};

enum class MutationMode : int
{
	allVariations,
	oneXformCoefs,
	addSymmetry,
	postXforms,
	colorPalette,
	deleteXform,
	allCoefs
};

enum class CrossMode : int
{
	unionOfTransforms,
	interpolate,
	alternate
};

enum class InkColorSource : int
{
	palette,
	glowHue
};

struct InkSettings
{
	bool enabled = false;
	ColorList paper = { 0.98f, 0.965f, 0.935f };
	bool autoExposure = true;
	double exposure = 0;
	double definition = 0.5;
	double faint = 0.1;
	double cores = 0.3;
	double paperThreshold = 0.06;
	double smoothing = 0.5;
	double grain = 0;
	InkColorSource colorSource = InkColorSource::palette;
};

struct Status
{
	bool ok = false;
	std::string message;
};

class Flame
{
public:
	Flame();
	explicit Flame(std::shared_ptr<FlameImpl> impl);

	std::string name() const;
	void setName(const std::string& name);
	int width() const;
	int height() const;
	void setSize(int width, int height);
	int xformCount() const;
	bool hasFinalXform() const;
	double parameter(FlameParameter parameter) const;
	void setParameter(FlameParameter parameter, double value);
	std::string xml() const;

	XformInfoList xforms() const;
	bool setXformField(int index, XformField field, double value);
	bool setAffine(int index, AffineKind kind, const Affine& affine);
	bool addVariation(int index, const std::string& name, VariationKind kind, double weight);
	bool removeVariation(int index, const std::string& name, VariationKind kind);
	bool setVariationWeight(int index, const std::string& name, VariationKind kind, double weight);
	bool setVariationParam(int index, const std::string& name, VariationKind kind, const std::string& param, double value);
	bool setXaos(int from, int to, double value);
	int addXform();
	int duplicateXform(int index);
	bool deleteXform(int index);
	bool addFinalXform();
	int appendXformFrom(const Flame& source, int index);

	ColorList paletteColors() const;
	void setPaletteColors(const ColorList& colors, const std::string& name);
	std::string paletteName() const;
	CurvePoints curvePoints(int channel) const;
	bool setCurvePoints(int channel, const CurvePoints& points);
	void resetCurves(int channel);
	bool flatten();
	bool unflatten();
	void addSymmetry(int symmetry);
	InkSettings ink() const;
	void setInk(const InkSettings& settings);

	const FlameImpl& impl() const;

private:
	FlameImpl& mutableImpl();

	std::shared_ptr<FlameImpl> m_Impl;
};

using FlameList = std::vector<Flame>;

struct LoadResult
{
	bool ok = false;
	std::string message;
	FlameList flames;
};

class FlameFile
{
public:
	static LoadResult load(const std::string& path);
	static LoadResult loadXml(const std::string& xml);
	static Status save(const std::string& path, const FlameList& flames);
	static std::string toXml(const FlameList& flames);
};

struct Image
{
	int width = 0;
	int height = 0;
	std::vector<std::uint8_t> rgba8;

	std::size_t byteCount() const;
	void copyPixels(std::uint8_t* destination) const;
};

struct RenderResult
{
	bool ok = false;
	std::string message;
	Image image;
};

struct PassResult
{
	bool ok = false;
	std::string message;
	bool finished = false;
	double progress = 0;
	Image image;
};

struct FinalRenderOptions
{
	bool earlyClip = false;
	bool yAxisUp = false;
	int strips = 0;
};

struct FloatImage
{
	int width = 0;
	int height = 0;
	std::vector<float> rgba;

	std::size_t valueCount() const;
	void copyValues(float* destination) const;
};

struct FinalRenderResult
{
	bool ok = false;
	std::string message;
	FloatImage image;
	int strips = 1;
};

class Renderer
{
public:
	explicit Renderer(RendererKind kind);
	Renderer(RendererKind kind, GpuBackend backend);

	bool isReady() const;
	RendererKind kind() const;
	bool usesDoublePrecision() const;
	std::string deviceName() const;
	std::string errorReport() const;
	RenderResult render(const Flame& flame);
	void setFlame(const Flame& flame, RenderImpact impact);
	PassResult step(int subBatches);
	FinalRenderResult renderFinal(const Flame& flame, const FinalRenderOptions& options);
	double finalProgress() const;
	void abort();

private:
	std::shared_ptr<RendererImpl> m_Impl;
};

Status initializeEngine(const std::string& paletteFilePath);
CatalogEntryList variationCatalog();
Flame randomFlame(int width, int height);
Flame mutatedFlame(const Flame& flame, MutationMode mode);
Flame crossedFlame(const Flame& first, const Flame& second, CrossMode mode);
FlameList rotationSequence(const Flame& flame, int frames, bool clockwise);
Status loadPaletteFile(const std::string& path);
StringList paletteCollections();
PaletteInfoList palettesInCollection(const std::string& collection);
ColorList adjustPalette(const ColorList& base, const PaletteAdjustmentValues& adjustment);
struct MetalKernelTranslation
{
	bool ok = false;
	std::string source;
	std::string error;
	StringList entryPoints;
};

struct KernelBuildReport
{
	int built = 0;
	StringList failures;
};

MetalKernelTranslation translateKernelToMetal(const std::string& openCLSource);
KernelBuildReport buildRendererKernels(GpuBackend backend, int variationStride);
bool gpuAvailable();
bool gpuBackendAvailable(GpuBackend backend);
void setGpuBackend(GpuBackend backend);
GpuBackend gpuBackend();
}
