#include "EKInternal.h"
#include "MetalKernelTranslator.h"
#include "DEOpenCLKernelCreator.h"
#include "FinalAccumOpenCLKernelCreator.h"

namespace ek
{
namespace
{
using NamedKernel = std::pair<std::string, std::string>;
using RandomSource = QTIsaac<ISAAC_SIZE, ISAAC_INT>;

EmberNs::Xform<float> randomXform(RandomSource& rand, std::initializer_list<EmberNs::Variation<float>*> variations)
{
	EmberNs::Xform<float> xform(0.25f, rand.Frand01<float>(), rand.Frand11<float>(), 1, rand.Frand11<float>(), rand.Frand11<float>(), rand.Frand11<float>(), rand.Frand11<float>(), rand.Frand11<float>(), rand.Frand11<float>());

	for (auto variation : variations)
		if (variation)
			xform.AddVariation(variation->Copy());

	return xform;
}

EmberNs::Ember<float> variationTestEmber(size_t index, RandomSource& rand)
{
	auto list = EmberNs::VariationList<float>::Instance();
	std::unique_ptr<EmberNs::Variation<float>> regular(list->GetVariationCopy(index, EmberNs::eVariationType::VARTYPE_REG));
	std::unique_ptr<EmberNs::Variation<float>> pre(list->GetVariationCopy("pre_" + regular->Name()));
	std::unique_ptr<EmberNs::Variation<float>> post(list->GetVariationCopy("post_" + regular->Name()));
	EmberNs::Ember<float> ember;
	ember.m_Name = std::to_string(index) + "_" + regular->Name();
	ember.AddXform(randomXform(rand, { pre.get() }));
	ember.AddXform(randomXform(rand, { regular.get() }));
	ember.AddXform(randomXform(rand, { post.get() }));
	ember.AddXform(randomXform(rand, { pre.get(), regular.get(), post.get() }));
	return ember;
}

std::string iterationKernel(EmberCLns::IterOpenCLKernelCreator<float>& creator, const EmberNs::Ember<float>& ember)
{
	std::pair<std::string, std::vector<float>> parameters, shared;
	EmberCLns::IterOpenCLKernelCreator<float>::ParVarIndexDefines(ember, parameters, false, true);
	EmberCLns::IterOpenCLKernelCreator<float>::SharedDataIndexDefines(ember, shared, true, true);
	return creator.CreateIterKernelString(ember, parameters.first, shared.first, true, 32);
}

std::vector<NamedKernel> filterKernels(EmberCLns::IterOpenCLKernelCreator<float>& iteration)
{
	EmberCLns::DEOpenCLKernelCreator density(false, false);
	EmberCLns::FinalAccumOpenCLKernelCreator accumulation(false);
	std::vector<NamedKernel> kernels
	{
		{ iteration.ZeroizeEntryPoint(), iteration.ZeroizeKernel() },
		{ iteration.SumHistEntryPoint(), iteration.SumHistKernel() },
		{ density.LogScaleAssignDEEntryPoint(), density.LogScaleAssignDEKernel() },
		{ accumulation.FinalAccumEntryPoint(true), accumulation.FinalAccumKernel(true) },
		{ accumulation.FinalAccumEntryPoint(false), accumulation.FinalAccumKernel(false) },
		{ accumulation.GammaCorrectionEntryPoint(), accumulation.GammaCorrectionKernel() }
	};

	for (size_t supersample = 1; supersample <= 4; supersample++)
		for (uint width : { 2u, 7u, 9u })
			kernels.emplace_back(density.GaussianDEEntryPoint(supersample, width), density.GaussianDEKernel(supersample, width));

	return kernels;
}

std::unique_ptr<EmberCLns::GpuWrapper> initializedWrapper(GpuBackend backend)
{
	const auto selected = backend == GpuBackend::metal ? EmberCLns::eGpuBackend::METAL : EmberCLns::eGpuBackend::OPENCL;
	auto wrapper = EmberCLns::GpuBackends::Create(selected);
	std::pair<size_t, size_t> device { 0, 0 };

	if (backend == GpuBackend::openCL && !EmberCLns::OpenCLInfo::Instance()->DeviceIndices().empty())
		device = EmberCLns::OpenCLInfo::Instance()->DeviceIndices().front();

	if (!wrapper || !wrapper->Init(device.first, device.second))
		throw std::runtime_error("The GPU backend could not be initialized");

	return wrapper;
}

void buildKernel(EmberCLns::GpuWrapper& wrapper, const std::string& name, const std::string& entryPoint, const std::string& source, KernelBuildReport& report)
{
	wrapper.ClearErrorReport();

	if (wrapper.AddProgram(entryPoint, source, entryPoint, false))
		report.built++;
	else
		report.failures.push_back(name + ": " + wrapper.ErrorReportString());
}
}

MetalKernelTranslation translateKernelToMetal(const std::string& openCLSource)
{
	const auto translated = EmberMetalNs::MetalKernelTranslator::Translate(openCLSource);
	MetalKernelTranslation result { translated.Ok(), translated.source, translated.error, {} };

	for (const auto& entry : translated.entries)
		result.entryPoints.push_back(entry.name);

	return result;
}

KernelBuildReport buildRendererKernels(GpuBackend backend, int variationStride)
{
	KernelBuildReport report;

	try
	{
		auto wrapper = initializedWrapper(backend);
		EmberCLns::IterOpenCLKernelCreator<float> iteration;
		RandomSource rand;

		for (const auto& [entryPoint, source] : filterKernels(iteration))
			buildKernel(*wrapper, entryPoint, entryPoint, source, report);

		for (size_t index = 0; index < EmberNs::VariationList<float>::Instance()->RegSize(); index += size_t(std::max(variationStride, 1)))
		{
			const auto ember = variationTestEmber(index, rand);
			buildKernel(*wrapper, ember.m_Name, iteration.IterEntryPoint(), iterationKernel(iteration, ember), report);
		}
	}
	catch (const std::exception& e)
	{
		report.failures.push_back(e.what());
	}

	return report;
}
}
