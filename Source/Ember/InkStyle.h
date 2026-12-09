#pragma once

#include "EmberDefines.h"

namespace EmberNs
{
enum class eInkColorSource : int
{
	PALETTE = 0,
	GLOW_HUE = 1
};

struct EMBER_API InkStyle
{
	bool m_Enabled = false;
	std::array<float, 3> m_Paper = { 0.98f, 0.965f, 0.935f };
	bool m_AutoExposure = true;
	float m_Exposure = 0;
	float m_Definition = 0.5f;
	float m_Faint = 0.1f;
	float m_Cores = 0.3f;
	float m_PaperThreshold = 0.06f;
	float m_Smoothing = 0.5f;
	float m_Grain = 0;
	eInkColorSource m_ColorSource = eInkColorSource::PALETTE;

	bool ParseAttribute(const std::string& name, const std::string& value);
	std::string ToXmlAttributes() const;
};

EMBER_API void ApplyInkStyle(const InkStyle& style, const std::vector<v4F>& source, v4F* pixels, size_t width, size_t height, float brightness);
}
