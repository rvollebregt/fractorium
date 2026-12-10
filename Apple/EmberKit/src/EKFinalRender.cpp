#include "EKInternal.h"

namespace ek
{
namespace
{
template <typename T>
std::size_t automaticStrips(EmberNs::Renderer<T, float>& renderer, std::size_t height, bool hostAccumulator)
{
	const auto memory = renderer.MemoryRequired(1, true, false);
	const auto required = static_cast<double>(memory.second + (hostAccumulator ? memory.first : 0));
	const auto available = static_cast<double>(renderer.MemoryAvailable()) * 0.8;

	if (available <= 0 || available >= required)
		return 1;

	return std::min(height, static_cast<std::size_t>(std::ceil(required / available)));
}

template <typename T>
bool usesHostAccumulator(EmberNs::Renderer<T, float>& renderer, const EmberNs::Ember<T>& ember)
{
	return renderer.RendererType() == EmberNs::eRendererType::OPENCL_RENDERER && ember.m_Ink.m_Enabled;
}

template <typename T>
T stripCenterY(const EmberNs::Ember<T>& ember, T centerBase, std::size_t strip)
{
	const T zoomScale = std::pow(T(2), ember.m_Zoom);
	return centerBase + ember.m_FinalRasH * T(strip) / (ember.m_PixelsPerUnit * zoomScale);
}

template <typename T>
bool renderStrips(EmberNs::Renderer<T, float>& renderer, EmberNs::Ember<T> ember, std::vector<v4F>& image, std::size_t strips, bool yAxisUp, ProgressTracker& progress)
{
	const auto realHeight = ember.m_FinalRasH;
	const T zoomScale = std::pow(T(2), ember.m_Zoom);
	const T stripHeight = T(realHeight) / T(strips);
	const T centerBase = ember.m_CenterY - ((strips - 1) * stripHeight) / (2 * ember.m_PixelsPerUnit * zoomScale);
	ember.m_Quality *= T(strips);
	ember.m_FinalRasH = static_cast<std::size_t>(std::ceil(stripHeight));
	auto randVec = renderer.RandVec();

	for (std::size_t strip = 0; strip < strips; strip++)
	{
		auto stripEmber = ember;
		stripEmber.m_CenterY = stripCenterY(ember, centerBase, strip);

		if (ember.m_FinalRasH * (strip + 1) > realHeight)
		{
			stripEmber.m_FinalRasH = realHeight - ember.m_FinalRasH * strip;
			stripEmber.m_CenterY -= (ember.m_FinalRasH - stripEmber.m_FinalRasH) * T(0.5) / (ember.m_PixelsPerUnit * zoomScale);
		}

		const auto offset = ember.m_FinalRasH * (yAxisUp ? (strips - strip - 1) : strip) * ember.m_FinalRasW;
		progress.strip = static_cast<int>(strip);
		renderer.RandVec(randVec);
		renderer.SetEmber(stripEmber, EmberNs::eProcessAction::FULL_RENDER, true);

		if (renderer.Run(image, 0, 0, false, offset) != EmberNs::eRenderStatus::RENDER_OK || renderer.Aborted())
			return false;
	}

	return true;
}

FloatImage toFloatImage(const std::vector<v4F>& buffer, std::size_t width, std::size_t height)
{
	FloatImage image { static_cast<int>(width), static_cast<int>(height), {} };
	image.rgba.resize(width * height * 4);

	for (std::size_t i = 0; i < width * height; i++)
	{
		image.rgba[i * 4 + 0] = buffer[i].r;
		image.rgba[i * 4 + 1] = buffer[i].g;
		image.rgba[i * 4 + 2] = buffer[i].b;
		image.rgba[i * 4 + 3] = buffer[i].a;
	}

	return image;
}

template <typename T>
FinalRenderResult renderFinalWith(EmberNs::Renderer<T, float>& renderer, EmberNs::Ember<T> ember, const FinalRenderOptions& options, RendererImpl& impl)
{
	ember.m_TemporalSamples = 1;
	renderer.EarlyClip(options.earlyClip);
	renderer.YAxisUp(options.yAxisUp);
	renderer.Callback(&impl.progress);
	renderer.SetEmber(ember, EmberNs::eProcessAction::FULL_RENDER, true);
	renderer.PrepFinalAccumVector(impl.buffer);
	std::fill(impl.buffer.begin(), impl.buffer.end(), v4F(0));
	const auto strips = options.strips > 0 ? static_cast<std::size_t>(options.strips) : automaticStrips(renderer, ember.m_FinalRasH, usesHostAccumulator(renderer, ember));
	impl.progress.strips = static_cast<int>(strips);
	impl.progress.overall = 0;
	const auto deferInk = ember.m_Ink.m_Enabled && strips > 1;
	renderer.DeferInk(deferInk);
	const auto ok = renderStrips(renderer, ember, impl.buffer, strips, options.yAxisUp, impl.progress);
	renderer.DeferInk(false);
	renderer.Callback(nullptr);

	if (ok && deferInk)
		renderer.FinishDeferredInk(impl.buffer, ember.m_FinalRasW, ember.m_FinalRasH);

	if (!ok)
		return { false, renderer.Aborted() ? "Aborted" : renderer.ErrorReportString(), {}, static_cast<int>(strips) };

	impl.progress.overall = 1;
	return { true, "", toFloatImage(impl.buffer, ember.m_FinalRasW, ember.m_FinalRasH), static_cast<int>(strips) };
}
}

std::size_t FloatImage::valueCount() const { return rgba.size(); }
void FloatImage::copyValues(float* destination) const { std::copy(rgba.begin(), rgba.end(), destination); }

FinalRenderResult Renderer::renderFinal(const Flame& flame, const FinalRenderOptions& options)
{
	try
	{
		if (m_Impl->gpuCL)
			m_Impl->gpuCL->OptAffine(true);

		if (m_Impl->gpu)
			return renderFinalWith<float>(*m_Impl->gpu, EmberNs::Ember<float>(flame.impl().ember), options, *m_Impl);

		if (m_Impl->cpu)
			return renderFinalWith<double>(*m_Impl->cpu, flame.impl().ember, options, *m_Impl);

		return { false, "The renderer is not ready: " + m_Impl->error, {}, 0 };
	}
	catch (const std::exception& e)
	{
		return { false, e.what(), {}, 0 };
	}
}

double Renderer::finalProgress() const
{
	return m_Impl->progress.overall.load();
}
}
