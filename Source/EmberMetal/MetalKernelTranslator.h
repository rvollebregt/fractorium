#pragma once

#include <cstdint>
#include <string>
#include <vector>

namespace EmberMetalNs
{
enum class MetalArgumentKind
{
	Scalar,
	Buffer,
	Texture
};

struct MetalKernelArgument
{
	std::string name;
	std::string type;
	MetalArgumentKind kind = MetalArgumentKind::Buffer;
	std::uint32_t index = 0;
};

struct MetalKernelEntry
{
	std::string name;
	std::vector<MetalKernelArgument> arguments;
};

struct MetalKernelSource
{
	std::string source;
	std::vector<MetalKernelEntry> entries;
	std::string error;

	bool Ok() const { return error.empty(); }
	const MetalKernelEntry* Entry(const std::string& name) const;
};

class MetalKernelTranslator
{
public:
	static MetalKernelSource Translate(const std::string& openCLSource);
	static std::string Preamble();
};
}
