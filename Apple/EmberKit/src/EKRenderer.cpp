#include "EKInternal.h"

namespace ek
{
namespace
{
std::uint8_t toByte(float channel)
{
	return static_cast<std::uint8_t>(std::clamp(channel * 255.0f, 0.0f, 255.0f));
}

Image toImage(const std::vector<v4F>& buffer, std::size_t width, std::size_t height)
{
	Image image { static_cast<int>(width), static_cast<int>(height), {} };
	image.rgba8.resize(width * height * 4);

	for (std::size_t i = 0; i < width * height; i++)
	{
		image.rgba8[i * 4 + 0] = toByte(buffer[i].r);
		image.rgba8[i * 4 + 1] = toByte(buffer[i].g);
		image.rgba8[i * 4 + 2] = toByte(buffer[i].b);
		image.rgba8[i * 4 + 3] = 255;
	}

	return image;
}

template <typename T>
RenderResult renderWith(EmberNs::Renderer<T, float>& renderer, EmberNs::Ember<T> ember, std::vector<v4F>& buffer)
{
	ember.m_TemporalSamples = 1;
	renderer.SetEmber(ember, EmberNs::eProcessAction::FULL_RENDER, true);
	renderer.PrepFinalAccumVector(buffer);

	if (renderer.Run(buffer) != EmberNs::eRenderStatus::RENDER_OK)
		return { false, renderer.ErrorReportString(), {} };

	return { true, "", toImage(buffer, ember.m_FinalRasW, ember.m_FinalRasH) };
}

template <typename T>
void applyFlame(EmberNs::Renderer<T, float>& renderer, EmberNs::Ember<T> ember, EmberNs::eProcessAction action, EmberCLns::RendererCL<float, float>* gpuCL)
{
	if (gpuCL)
		gpuCL->OptAffine(false);

	ember.m_TemporalSamples = 1;
	renderer.SetEmber(ember, action, true);
}

template <typename T>
double progressOf(const EmberNs::Renderer<T, float>& renderer, bool finished)
{
	const auto total = static_cast<double>(renderer.ItersPerTemporalSample());

	if (finished || total <= 0)
		return finished ? 1.0 : 0.0;

	return std::min(1.0, static_cast<double>(renderer.Stats().m_Iters) / total);
}

template <typename T>
std::string failureMessage(EmberNs::Renderer<T, float>& renderer, EmberNs::eRenderStatus status)
{
	const auto report = renderer.ErrorReportString();
	const auto aborted = status == EmberNs::eRenderStatus::RENDER_ABORT || renderer.Aborted() || report.empty();
	return aborted ? "Aborted" : report;
}

template <typename T>
PassResult stepWith(EmberNs::Renderer<T, float>& renderer, int subBatches, RendererImpl& impl)
{
	const auto status = renderer.Run(impl.buffer, 0, static_cast<std::size_t>(std::max(subBatches, 1)), true);

	if (status != EmberNs::eRenderStatus::RENDER_OK)
		return { false, failureMessage(renderer, status), false, 0, {} };

	const auto finished = renderer.ProcessState() == EmberNs::eProcessState::ACCUM_DONE;
	return { true, "", finished, progressOf(renderer, finished), toImage(impl.buffer, impl.width, impl.height) };
}

bool adoptGpuRenderer(RendererImpl& impl, std::unique_ptr<EmberCLns::RendererCL<float, float>> renderer)
{
	if (!renderer->Ok())
	{
		impl.error = renderer->ErrorReportString();
		return false;
	}

	impl.deviceName = renderer->Devices().front()->m_Wrapper.DeviceName();
	impl.gpuCL = renderer.get();
	impl.gpu = std::move(renderer);
	return true;
}

void createMetalRenderer(RendererImpl& impl)
{
	if (!EmberMetalNs::MetalWrapper::DeviceAvailable())
	{
		impl.error = "No Metal device is available.";
		return;
	}

	std::vector<std::pair<std::size_t, std::size_t>> devices { { 0, 0 } };
	adoptGpuRenderer(impl, std::make_unique<EmberCLns::RendererCL<float, float>>(devices, false, 0, EmberCLns::eGpuBackend::METAL));
}

void createOpenCLRenderer(RendererImpl& impl)
{
	auto info = EmberCLns::OpenCLInfo::Instance();

	if (!info->Ok() || info->DeviceIndices().empty())
	{
		impl.error = "No OpenCL device is available.";
		return;
	}

	std::vector<std::pair<std::size_t, std::size_t>> devices { info->DeviceIndices().front() };
	adoptGpuRenderer(impl, std::make_unique<EmberCLns::RendererCL<float, float>>(devices, false, 0, EmberCLns::eGpuBackend::OPENCL));
}

void createGpuRenderer(RendererImpl& impl, GpuBackend backend)
{
	if (backend == GpuBackend::metal)
		createMetalRenderer(impl);
	else
		createOpenCLRenderer(impl);
}

void createCpuRenderer(RendererImpl& impl)
{
	auto renderer = std::make_unique<EmberNs::Renderer<double, float>>();
	renderer->ThreadCount(EmberNs::Timing::ProcessorCount());
	impl.deviceName = "CPU";
	impl.cpu = std::move(renderer);
}
}

std::size_t Image::byteCount() const { return rgba8.size(); }
void Image::copyPixels(std::uint8_t* destination) const { std::copy(rgba8.begin(), rgba8.end(), destination); }

Renderer::Renderer(RendererKind kind)
	: Renderer(kind, gpuBackend())
{
}

Renderer::Renderer(RendererKind kind, GpuBackend backend)
	: m_Impl(std::make_shared<RendererImpl>())
{
	m_Impl->kind = kind;

	try
	{
		if (kind == RendererKind::gpu)
			createGpuRenderer(*m_Impl, backend);
		else
			createCpuRenderer(*m_Impl);
	}
	catch (const std::exception& e)
	{
		m_Impl->error = e.what();
	}
}

bool Renderer::isReady() const { return m_Impl->gpu != nullptr || m_Impl->cpu != nullptr; }
RendererKind Renderer::kind() const { return m_Impl->kind; }
bool Renderer::usesDoublePrecision() const { return m_Impl->cpu != nullptr; }
std::string Renderer::deviceName() const { return m_Impl->deviceName; }

std::string Renderer::errorReport() const
{
	if (m_Impl->gpu)
		return m_Impl->error + m_Impl->gpu->ErrorReportString();

	if (m_Impl->cpu)
		return m_Impl->error + m_Impl->cpu->ErrorReportString();

	return m_Impl->error;
}

RenderResult Renderer::render(const Flame& flame)
{
	try
	{
		if (m_Impl->gpuCL)
			m_Impl->gpuCL->OptAffine(true);

		if (m_Impl->gpu)
			return renderWith<float>(*m_Impl->gpu, EmberNs::Ember<float>(flame.impl().ember), m_Impl->buffer);

		if (m_Impl->cpu)
			return renderWith<double>(*m_Impl->cpu, flame.impl().ember, m_Impl->buffer);

		return { false, "The renderer is not ready: " + m_Impl->error, {} };
	}
	catch (const std::exception& e)
	{
		return { false, e.what(), {} };
	}
}

void Renderer::setFlame(const Flame& flame, RenderImpact impact)
{
	try
	{
		const auto action = static_cast<EmberNs::eProcessAction>(impact);
		m_Impl->width = flame.width();
		m_Impl->height = flame.height();

		if (m_Impl->gpu)
			applyFlame<float>(*m_Impl->gpu, EmberNs::Ember<float>(flame.impl().ember), action, m_Impl->gpuCL);

		if (m_Impl->cpu)
			applyFlame<double>(*m_Impl->cpu, flame.impl().ember, action, nullptr);
	}
	catch (const std::exception& e)
	{
		m_Impl->error = e.what();
	}
}

PassResult Renderer::step(int subBatches)
{
	try
	{
		if (m_Impl->gpu)
			return stepWith<float>(*m_Impl->gpu, subBatches, *m_Impl);

		if (m_Impl->cpu)
			return stepWith<double>(*m_Impl->cpu, subBatches, *m_Impl);

		return { false, "The renderer is not ready: " + m_Impl->error, false, 0, {} };
	}
	catch (const std::exception& e)
	{
		return { false, e.what(), false, 0, {} };
	}
}

void Renderer::abort()
{
	if (m_Impl->gpu)
		m_Impl->gpu->Abort();

	if (m_Impl->cpu)
		m_Impl->cpu->Abort();
}
}
