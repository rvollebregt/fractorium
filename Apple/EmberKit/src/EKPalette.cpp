#include "EKInternal.h"
#include <filesystem>

namespace ek
{
namespace
{
using PaletteF = EmberNs::Palette<float>;

ColorList colorsOf(const PaletteF& palette)
{
	ColorList colors;
	colors.reserve(palette.m_Entries.size() * 4);

	for (const auto& entry : palette.m_Entries)
		colors.insert(colors.end(), { entry.r, entry.g, entry.b, entry.a });

	return colors;
}

void assignColors(PaletteF& palette, const ColorList& colors)
{
	palette.m_Entries.resize(colors.size() / 4);

	for (std::size_t i = 0; i < palette.m_Entries.size(); i++)
		palette.m_Entries[i] = v4F(colors[i * 4], colors[i * 4 + 1], colors[i * 4 + 2], colors[i * 4 + 3]);
}

double engineContrast(double contrast)
{
	return (contrast > 0 ? contrast * 2.0 : contrast) / 100.0;
}
}

ColorList Flame::paletteColors() const
{
	return colorsOf(m_Impl->ember.m_Palette);
}

void Flame::setPaletteColors(const ColorList& colors, const std::string& name)
{
	if (colors.size() < 4)
		return;

	auto& palette = mutableImpl().ember.m_Palette;
	assignColors(palette, colors);
	palette.m_Name = name;
	palette.m_Index = -1;
	palette.m_SourceColors.clear();
}

std::string Flame::paletteName() const
{
	return m_Impl->ember.m_Palette.m_Name;
}

Status loadPaletteFile(const std::string& path)
{
	try
	{
		if (!std::filesystem::exists(path))
			return { false, "Palette file not found: " + path };

		auto list = EmberNs::PaletteList<float>::Instance();
		list->Add(path);

		if (!list->GetPaletteListByFullPath(path))
			return { false, "Could not read palettes from " + path + ": " + list->ErrorReportString() };

		return { true, "" };
	}
	catch (const std::exception& e)
	{
		return { false, e.what() };
	}
}

StringList paletteCollections()
{
	StringList result;
	auto list = EmberNs::PaletteList<float>::Instance();

	for (std::size_t i = 0; i < list->Size(); i++)
		result.push_back(list->Name(i));

	return result;
}

PaletteInfoList palettesInCollection(const std::string& collection)
{
	PaletteInfoList result;
	auto palettes = EmberNs::PaletteList<float>::Instance()->GetPaletteListByFullPath(collection);

	if (!palettes)
		return result;

	for (const auto& palette : *palettes)
		result.push_back({ palette.m_Name, colorsOf(palette) });

	return result;
}

ColorList adjustPalette(const ColorList& base, const PaletteAdjustmentValues& adjustment)
{
	try
	{
		PaletteF source;
		PaletteF adjusted;
		assignColors(source, base);
		source.MakeAdjustedPalette(adjusted, 0, adjustment.hue / 360.0, adjustment.saturation / 100.0, adjustment.brightness / 255.0,
								   engineContrast(adjustment.contrast), static_cast<unsigned int>(std::max(adjustment.blur, 0)),
								   static_cast<unsigned int>(std::max(adjustment.frequency, 1)));
		return colorsOf(adjusted);
	}
	catch (const std::exception&)
	{
		return base;
	}
}
}

namespace ek
{
namespace
{
bool validChannel(int channel)
{
	return channel >= 0 && channel < 4;
}
}

CurvePoints Flame::curvePoints(int channel) const
{
	CurvePoints result;

	if (!validChannel(channel))
		return result;

	for (const auto& point : m_Impl->ember.m_Curves.m_Points[static_cast<std::size_t>(channel)])
		result.insert(result.end(), { point.x, point.y });

	return result;
}

bool Flame::setCurvePoints(int channel, const CurvePoints& points)
{
	if (!validChannel(channel) || points.size() < 4 || points.size() % 2 != 0)
		return false;

	auto& target = mutableImpl().ember.m_Curves.m_Points[static_cast<std::size_t>(channel)];
	target.clear();

	for (std::size_t i = 0; i < points.size(); i += 2)
		target.emplace_back(static_cast<float>(points[i]), static_cast<float>(points[i + 1]));

	return true;
}

void Flame::resetCurves(int channel)
{
	auto& curves = mutableImpl().ember.m_Curves;

	if (validChannel(channel))
		curves.Init(static_cast<std::size_t>(channel));
	else
		curves.Init();
}
}
