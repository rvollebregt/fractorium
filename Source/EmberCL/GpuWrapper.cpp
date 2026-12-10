#include "EmberCLPch.h"
#include "GpuWrapper.h"
#include "OpenCLWrapper.h"

namespace EmberCLns
{
namespace
{
std::map<eGpuBackend, GpuWrapperFactory>& Factories()
{
	static std::map<eGpuBackend, GpuWrapperFactory> factories
	{
		{ eGpuBackend::OPENCL, []() -> unique_ptr<GpuWrapper> { return std::make_unique<OpenCLWrapper>(); } }
	};
	return factories;
}

std::mutex& FactoriesMutex()
{
	static std::mutex mutex;
	return mutex;
}
}

void GpuBackends::Register(eGpuBackend backend, GpuWrapperFactory factory)
{
	std::lock_guard<std::mutex> lock(FactoriesMutex());
	Factories()[backend] = std::move(factory);
}

bool GpuBackends::Available(eGpuBackend backend)
{
	std::lock_guard<std::mutex> lock(FactoriesMutex());
	return Factories().count(backend) > 0;
}

unique_ptr<GpuWrapper> GpuBackends::Create(eGpuBackend backend)
{
	GpuWrapperFactory factory;
	{
		std::lock_guard<std::mutex> lock(FactoriesMutex());
		const auto found = Factories().find(backend);

		if (found == Factories().end())
			return nullptr;

		factory = found->second;
	}
	return factory();
}
}
