#include "EmberPch.h"
#include "InkStyle.h"

namespace EmberNs
{
namespace
{
using FloatMember = float InkStyle::*;

const std::vector<std::pair<std::string, FloatMember>>& FloatAttributes()
{
	static const std::vector<std::pair<std::string, FloatMember>> attributes =
	{
		{ "ink_exposure", &InkStyle::m_Exposure },
		{ "ink_definition", &InkStyle::m_Definition },
		{ "ink_faint", &InkStyle::m_Faint },
		{ "ink_cores", &InkStyle::m_Cores },
		{ "ink_paper_threshold", &InkStyle::m_PaperThreshold },
		{ "ink_smoothing", &InkStyle::m_Smoothing },
		{ "ink_grain", &InkStyle::m_Grain }
	};
	return attributes;
}

const std::vector<std::pair<std::string, eInkColorSource>>& ColorSourceNames()
{
	static const std::vector<std::pair<std::string, eInkColorSource>> names =
	{
		{ "palette", eInkColorSource::PALETTE },
		{ "glow_hue", eInkColorSource::GLOW_HUE }
	};
	return names;
}

std::vector<float> ParseFloats(const std::string& value)
{
	std::istringstream stream(value);
	std::vector<float> values;
	float number;

	while (stream >> number)
		values.push_back(number);

	return values;
}

bool ParseColor(const std::string& value, std::array<float, 3>& color)
{
	const auto numbers = ParseFloats(value);

	if (numbers.size() != 3)
		return false;

	color = { numbers[0], numbers[1], numbers[2] };
	return true;
}

bool ParseFlag(const std::string& value)
{
	return value == "1" || value == "true";
}

bool ParseColorSource(const std::string& value, eInkColorSource& source)
{
	for (const auto& entry : ColorSourceNames())
		if (entry.first == value)
		{
			source = entry.second;
			return true;
		}

	return false;
}

std::string ColorSourceName(eInkColorSource source)
{
	for (const auto& entry : ColorSourceNames())
		if (entry.second == source)
			return entry.first;

	return "palette";
}

void WriteColor(std::ostringstream& os, const std::array<float, 3>& color)
{
	os << color[0] << " " << color[1] << " " << color[2];
}
}

bool InkStyle::ParseAttribute(const std::string& name, const std::string& value)
{
	for (const auto& entry : FloatAttributes())
		if (entry.first == name)
		{
			this->*entry.second = static_cast<float>(std::atof(value.c_str()));
			return true;
		}

	if (name == "ink")
		m_Enabled = ParseFlag(value);
	else if (name == "ink_auto_exposure")
		m_AutoExposure = ParseFlag(value);
	else if (name == "ink_colors")
		ParseColorSource(value, m_ColorSource);
	else if (name == "ink_paper")
		ParseColor(value, m_Paper);
	else
		return false;

	return true;
}

std::string InkStyle::ToXmlAttributes() const
{
	if (!m_Enabled)
		return "";

	std::ostringstream os;
	os << " ink=\"1\" ink_paper=\"";
	WriteColor(os, m_Paper);
	os << "\" ink_auto_exposure=\"" << (m_AutoExposure ? 1 : 0) << "\"";

	for (const auto& entry : FloatAttributes())
		os << " " << entry.first << "=\"" << this->*entry.second << "\"";

	os << " ink_colors=\"" << ColorSourceName(m_ColorSource) << "\"";
	return os.str();
}
}
