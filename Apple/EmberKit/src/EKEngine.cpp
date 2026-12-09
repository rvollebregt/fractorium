#include "EKInternal.h"
#include <filesystem>

namespace ek
{
namespace
{
struct EngineSingletons
{
	std::shared_ptr<EmberNs::VarFuncs<float>> varFuncsFloat;
	std::shared_ptr<EmberNs::VarFuncs<double>> varFuncsDouble;
	std::shared_ptr<EmberNs::VariationList<float>> variationsFloat;
	std::shared_ptr<EmberNs::VariationList<double>> variationsDouble;
	std::shared_ptr<EmberNs::PaletteList<float>> palettes;
	std::string palettePath;
};

EngineSingletons& singletons()
{
	static EngineSingletons instance;
	return instance;
}

void createSingletons(EngineSingletons& s)
{
	s.varFuncsFloat = EmberNs::VarFuncs<float>::Instance();
	s.varFuncsDouble = EmberNs::VarFuncs<double>::Instance();
	s.variationsFloat = EmberNs::VariationList<float>::Instance();
	s.variationsDouble = EmberNs::VariationList<double>::Instance();
	s.palettes = EmberNs::PaletteList<float>::Instance();
}
}

Status initializeEngine(const std::string& paletteFilePath)
{
	try
	{
		auto& s = singletons();

		if (!s.palettes)
			createSingletons(s);

		if (!paletteFilePath.empty() && !std::filesystem::exists(paletteFilePath))
			return { false, "Palette file not found: " + paletteFilePath };

		if (!paletteFilePath.empty())
		{
			s.palettes->Add(paletteFilePath);
			s.palettePath = paletteFilePath;
		}

		if (!paletteFilePath.empty() && s.palettes->Size() == 0)
			return { false, "Could not load palettes from " + paletteFilePath + ": " + s.palettes->ErrorReportString() };

		return { true, "" };
	}
	catch (const std::exception& e)
	{
		return { false, e.what() };
	}
}

const std::string& enginePalettePath()
{
	return singletons().palettePath;
}

bool gpuAvailable()
{
	try
	{
		auto info = EmberCLns::OpenCLInfo::Instance();
		return info->Ok() && !info->DeviceIndices().empty();
	}
	catch (...)
	{
		return false;
	}
}
}
