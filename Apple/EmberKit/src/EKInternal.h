#pragma once

#include "EmberKit.h"
#include "RendererCL.h"
#include "OpenCLInfo.h"
#include "MetalWrapper.h"
#include "XmlToEmber.h"
#include "EmberToXml.h"
#include "VariationList.h"
#include "PaletteList.h"
#include "VarFuncs.h"
#include <atomic>

namespace ek
{
const std::string& enginePalettePath();

struct FlameImpl
{
	EmberNs::Ember<double> ember;
};

struct ProgressTracker : public EmberNs::RenderCallback
{
	std::atomic<double> overall { 0 };
	std::atomic<int> strip { 0 };
	std::atomic<int> strips { 1 };

	int ProgressFunc(EmberNs::Ember<float>& ember, void* foo, double fraction, int stage, double etaMs) override { return report(fraction, stage); }
	int ProgressFunc(EmberNs::Ember<double>& ember, void* foo, double fraction, int stage, double etaMs) override { return report(fraction, stage); }

	int report(double fraction, int stage)
	{
		static const double stageStart[] = { 0.0, 0.85, 0.95 };
		static const double stageSpan[] = { 0.85, 0.10, 0.05 };
		const auto index = std::clamp(stage, 0, 2);
		const auto withinStrip = stageStart[index] + stageSpan[index] * std::clamp(fraction / 100.0, 0.0, 1.0);
		overall = (strip.load() + withinStrip) / std::max(strips.load(), 1);
		return 1;
	}
};

struct RendererImpl
{
	RendererKind kind = RendererKind::cpu;
	std::unique_ptr<EmberNs::Renderer<float, float>> gpu;
	EmberCLns::RendererCL<float, float>* gpuCL = nullptr;
	std::unique_ptr<EmberNs::Renderer<double, float>> cpu;
	std::vector<v4F> buffer;
	std::string deviceName;
	std::string error;
	int width = 0;
	int height = 0;
	ProgressTracker progress;
};
}
