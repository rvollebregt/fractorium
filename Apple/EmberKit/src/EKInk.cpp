#include "EKInternal.h"

namespace ek
{
namespace
{

float clamped(double value, double minimum, double maximum)
{
	return static_cast<float>(std::clamp(value, minimum, maximum));
}
}

InkSettings Flame::ink() const
{
	const auto& style = m_Impl->ember.m_Ink;
	InkSettings settings;
	settings.enabled = style.m_Enabled;
	settings.paper = ColorList(style.m_Paper.begin(), style.m_Paper.end());
	settings.autoExposure = style.m_AutoExposure;
	settings.exposure = style.m_Exposure;
	settings.definition = style.m_Definition;
	settings.faint = style.m_Faint;
	settings.cores = style.m_Cores;
	settings.paperThreshold = style.m_PaperThreshold;
	settings.smoothing = style.m_Smoothing;
	settings.grain = style.m_Grain;
	settings.colorSource = static_cast<InkColorSource>(style.m_ColorSource);
	return settings;
}

void Flame::setInk(const InkSettings& settings)
{
	auto& style = mutableImpl().ember.m_Ink;
	style.m_Enabled = settings.enabled;

	if (settings.paper.size() == 3)
		style.m_Paper = { settings.paper[0], settings.paper[1], settings.paper[2] };

	style.m_AutoExposure = settings.autoExposure;
	style.m_Exposure = clamped(settings.exposure, -4, 4);
	style.m_Definition = clamped(settings.definition, 0, 2);
	style.m_Faint = clamped(settings.faint, 0, 1);
	style.m_Cores = clamped(settings.cores, 0, 1);
	style.m_PaperThreshold = clamped(settings.paperThreshold, 0, 1);
	style.m_Smoothing = clamped(settings.smoothing, 0, 1);
	style.m_Grain = clamped(settings.grain, 0, 1);
	style.m_ColorSource = static_cast<EmberNs::eInkColorSource>(settings.colorSource);
}
}
