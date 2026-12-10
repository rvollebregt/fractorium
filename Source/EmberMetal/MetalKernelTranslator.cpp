#include "MetalKernelTranslator.h"

#include <algorithm>
#include <regex>
#include <sstream>
#include <stdexcept>

namespace EmberMetalNs
{
namespace
{
const char* const PreambleText =
	"#include <metal_stdlib>\n"
	"using namespace metal;\n"
	"#define barrier(flags) threadgroup_barrier(flags)\n"
	"#define CLK_LOCAL_MEM_FENCE mem_flags::mem_threadgroup\n"
	"#define CLK_GLOBAL_MEM_FENCE mem_flags::mem_device\n"
	"#define mul_hi(a, b) mulhi(a, b)\n"
	"#define mad(a, b, c) fma(a, b, c)\n"
	"#define get_local_id(d) (size_t(emberThreadInGroup[d]))\n"
	"#define get_group_id(d) (size_t(emberGroupInGrid[d]))\n"
	"#define get_global_id(d) (size_t(emberThreadInGrid[d]))\n"
	"#define get_local_size(d) (size_t(emberThreadsPerGroup[d]))\n"
	"#define get_num_groups(d) (size_t(emberGroupsPerGrid[d]))\n"
	"#define get_global_size(d) (size_t(emberThreadsPerGrid[d]))\n"
	"#define M_PI M_PI_F\n"
	"#define M_PI_2 M_PI_2_F\n"
	"#define M_PI_4 M_PI_4_F\n"
	"#define M_1_PI M_1_PI_F\n"
	"#define M_2_PI M_2_PI_F\n"
	"#define M_E M_E_F\n"
	"#define M_SQRT2 M_SQRT2_F\n"
	"#define M_SQRT1_2 M_SQRT1_2_F\n"
	"#define M_LN2 M_LN2_F\n"
	"#define M_LN10 M_LN10_F\n"
	"#define M_LOG2E M_LOG2E_F\n"
	"#define M_LOG10E M_LOG10E_F\n"
	"#define M_2_SQRTPI M_2_SQRTPI_F\n"
	"inline float sincos(float x, thread float* cosValue) { return metal::sincos(x, *cosValue); }\n"
	"inline float modf(float x, thread float* integral) { return metal::modf(x, *integral); }\n"
	"inline float log1p(float x) { float u = 1.0f + x; return u == 1.0f ? x : log(u) * x / (u - 1.0f); }\n"
	"inline float erf(float x)\n"
	"{\n"
	"	float t = 1.0f / (1.0f + 0.3275911f * fabs(x));\n"
	"	float y = 1.0f - (((((1.061405429f * t - 1.453152027f) * t) + 1.421413741f) * t - 0.284496736f) * t + 0.254829592f) * t * exp(-x * x);\n"
	"	return copysign(y, x);\n"
	"}\n"
	"inline float lgamma(float x)\n"
	"{\n"
	"	float z = x < 0.5f ? 1.0f - x : x;\n"
	"	float a = 0.99999999999980993f + 676.5203681218851f / z - 1259.1392167224028f / (z + 1.0f) + 771.32342877765313f / (z + 2.0f)\n"
	"		- 176.61502916214059f / (z + 3.0f) + 12.507343278686905f / (z + 4.0f) - 0.13857109526572012f / (z + 5.0f)\n"
	"		+ 9.9843695780195716e-6f / (z + 6.0f) + 1.5056327351493116e-7f / (z + 7.0f);\n"
	"	float t = z + 6.5f;\n"
	"	float g = 0.91893853320467274f + (z - 0.5f) * log(t) - t + log(a / z * z);\n"
	"	return x < 0.5f ? log(M_PI_F / fabs(sin(M_PI_F * x))) - g : g;\n"
	"}\n";

const char* const ThreadPositionParameters =
	",\n"
	"	uint3 emberThreadInGroup [[thread_position_in_threadgroup]],\n"
	"	uint3 emberGroupInGrid [[threadgroup_position_in_grid]],\n"
	"	uint3 emberThreadInGrid [[thread_position_in_grid]],\n"
	"	uint3 emberThreadsPerGroup [[threads_per_threadgroup]],\n"
	"	uint3 emberGroupsPerGrid [[threadgroups_per_grid]],\n"
	"	uint3 emberThreadsPerGrid [[threads_per_grid]]";

bool Contains(const std::string& text, const std::string& part)
{
	return text.find(part) != std::string::npos;
}

std::string Trim(const std::string& text)
{
	const auto first = text.find_first_not_of(" \t\r\n");

	if (first == std::string::npos)
		return "";

	const auto last = text.find_last_not_of(" \t\r\n");
	return text.substr(first, last - first + 1);
}

bool HasAddressSpace(const std::string& parameter)
{
	static const std::regex spaces(R"(\b(device|constant|threadgroup|thread|__global|__constant|__local|__private)\b)");
	return std::regex_search(parameter, spaces);
}

std::vector<std::string> SplitTopLevel(const std::string& text, char separator)
{
	std::vector<std::string> parts;
	std::string current;
	int depth = 0;

	for (const auto c : text)
	{
		depth += (c == '(' || c == '<' || c == '[') ? 1 : (c == ')' || c == '>' || c == ']') ? -1 : 0;

		if (c == separator && depth == 0)
		{
			parts.push_back(current);
			current.clear();
		}
		else
			current += c;
	}

	if (!Trim(current).empty())
		parts.push_back(current);

	return parts;
}

std::string QualifyPrivatePointers(const std::string& parameterList)
{
	std::string result;
	auto parameters = SplitTopLevel(parameterList, ',');

	for (size_t i = 0; i < parameters.size(); i++)
	{
		auto parameter = Trim(parameters[i]);

		if (Contains(parameter, "*") && !HasAddressSpace(parameter))
			parameter = "thread " + parameter;

		result += (i ? ", " : "") + parameter;
	}

	return result;
}

bool IsControlKeyword(const std::string& word)
{
	static const std::vector<std::string> keywords { "if", "else", "while", "for", "switch", "return", "do", "kernel", "sizeof" };
	return std::find(keywords.begin(), keywords.end(), word) != keywords.end();
}

std::string QualifyFunctionParameters(const std::string& source)
{
	static const std::regex definition(R"(\b([A-Za-z_][A-Za-z_0-9]*)(\s+)([A-Za-z_][A-Za-z_0-9]*)(\s*)\(([^(){};#]*)\)(\s*)\{)");
	std::string result;
	auto position = source.cbegin();
	std::smatch match;

	while (std::regex_search(position, source.cend(), match, definition))
	{
		result.append(position, match[0].first);
		const auto isFunction = !IsControlKeyword(match[1]) && !IsControlKeyword(match[3]);
		result += isFunction
			? match[1].str() + match[2].str() + match[3].str() + match[4].str() + "(" + QualifyPrivatePointers(match[5]) + ")" + match[6].str() + "{"
			: match[0].str();
		position = match[0].second;
	}

	result.append(position, source.cend());
	return result;
}

std::string ReplaceKeywords(std::string line)
{
	static const std::vector<std::pair<std::regex, std::string>> replacements =
	{
		{ std::regex(R"(\b__global\b)"), "device" },
		{ std::regex(R"(\b__constant\b)"), "constant" },
		{ std::regex(R"(\b__local\b)"), "threadgroup" },
		{ std::regex(R"(\b__private\b)"), "thread" },
		{ std::regex(R"(\bdouble\b)"), "float" },
		{ std::regex(R"(__attribute__\s*\(\(\s*packed\s*\)\))"), "" },
		{ std::regex(R"(\(((real|float|int|uint|uchar)[234](_t)?)\)\s*\()"), "$1(" },
		{ std::regex(R"(read_imagef\s*\(\s*([A-Za-z_][A-Za-z_0-9]*)\s*,\s*[A-Za-z_][A-Za-z_0-9]*\s*,\s*([^)]*)\))"), "$1.read(uint2(clamp(int2($2), int2(0), int2(int($1.get_width()) - 1, int($1.get_height()) - 1))))" },
		{ std::regex(R"(write_imagef\s*\(\s*([A-Za-z_][A-Za-z_0-9]*)\s*,\s*([A-Za-z_][A-Za-z_0-9.]*)\s*,\s*(.*)\);)"), "$1.write(float4($3), uint2($2));" }
	};

	for (const auto& [pattern, replacement] : replacements)
		line = std::regex_replace(line, pattern, replacement);

	return line;
}

bool IsDroppedLine(const std::string& line)
{
	const auto trimmed = Trim(line);
	return trimmed.rfind("#pragma OPENCL", 0) == 0 || trimmed.rfind("#define fma(a, b, c) mad(", 0) == 0;
}

std::string RemoveSamplerDeclarations(const std::string& source)
{
	static const std::regex sampler(R"((const\s+)?sampler_t\s+[A-Za-z_][A-Za-z_0-9]*\s*=[^;]*;)");
	return std::regex_replace(source, sampler, "");
}

MetalKernelArgument TranslateKernelParameter(const std::string& parameter, std::uint32_t& bufferIndex, std::uint32_t& textureIndex)
{
	static const std::regex nameAtEnd(R"(([A-Za-z_][A-Za-z_0-9]*)\s*$)");
	std::smatch match;
	std::regex_search(parameter, match, nameAtEnd);
	MetalKernelArgument argument;
	argument.name = match[1];
	auto type = Trim(parameter.substr(0, parameter.size() - match[0].length()));

	if (Contains(type, "image2d_t"))
	{
		argument.kind = MetalArgumentKind::Texture;
		argument.index = textureIndex++;
		argument.type = Contains(type, "__write_only") ? "texture2d<float, access::write>" : "texture2d<float, access::read>";
		return argument;
	}

	argument.index = bufferIndex++;
	argument.kind = Contains(type, "*") ? MetalArgumentKind::Buffer : MetalArgumentKind::Scalar;
	argument.type = argument.kind == MetalArgumentKind::Buffer ? ReplaceKeywords(type) : "constant " + std::regex_replace(type, std::regex(R"(\bconst\s+)"), "") + "&";
	return argument;
}

std::string KernelParameterText(const MetalKernelArgument& argument)
{
	const auto binding = argument.kind == MetalArgumentKind::Texture ? "texture" : "buffer";
	return "\t" + argument.type + " " + argument.name + " [[" + binding + "(" + std::to_string(argument.index) + ")]]";
}

MetalKernelEntry TranslateKernelParameters(const std::string& name, const std::string& parameterList, std::string& text)
{
	MetalKernelEntry entry { name, {} };
	std::uint32_t bufferIndex = 0, textureIndex = 0;

	for (const auto& parameter : SplitTopLevel(parameterList, ','))
	{
		if (Trim(parameter).empty())
			continue;

		entry.arguments.push_back(TranslateKernelParameter(Trim(parameter), bufferIndex, textureIndex));
		text += (entry.arguments.size() > 1 ? ",\n" : "\n") + KernelParameterText(entry.arguments.back());
	}

	text += ThreadPositionParameters;
	return entry;
}

size_t MatchingParenthesis(const std::string& source, size_t open)
{
	int depth = 0;

	for (auto i = open; i < source.size(); i++)
	{
		depth += source[i] == '(' ? 1 : source[i] == ')' ? -1 : 0;

		if (depth == 0)
			return i;
	}

	throw std::runtime_error("Unbalanced kernel parameter list");
}

std::string TranslateKernels(const std::string& source, std::vector<MetalKernelEntry>& entries)
{
	static const std::regex kernelStart(R"(__kernel\s+void\s+([A-Za-z_][A-Za-z_0-9]*)\s*\()");
	std::string result;
	auto position = source.cbegin();
	std::smatch match;

	while (std::regex_search(position, source.cend(), match, kernelStart))
	{
		const auto open = static_cast<size_t>(match[0].second - source.cbegin()) - 1;
		const auto close = MatchingParenthesis(source, open);
		result.append(position, match[0].first);
		result += "kernel void " + match[1].str() + "(";
		entries.push_back(TranslateKernelParameters(match[1], source.substr(open + 1, close - open - 1), result));
		result += ")";
		position = source.cbegin() + static_cast<std::ptrdiff_t>(close + 1);
	}

	result.append(position, source.cend());
	return result;
}

std::string TranslateLines(const std::string& source)
{
	std::istringstream input(source);
	std::ostringstream output;
	std::string line;

	while (std::getline(input, line))
	{
		if (IsDroppedLine(line))
			continue;

		output << ReplaceKeywords(line) << '\n';
	}

	return output.str();
}
}

const MetalKernelEntry* MetalKernelSource::Entry(const std::string& name) const
{
	for (const auto& entry : entries)
		if (entry.name == name)
			return &entry;

	return nullptr;
}

std::string MetalKernelTranslator::Preamble()
{
	return PreambleText;
}

MetalKernelSource MetalKernelTranslator::Translate(const std::string& openCLSource)
{
	MetalKernelSource result;

	try
	{
		auto kernels = TranslateKernels(RemoveSamplerDeclarations(openCLSource), result.entries);
		result.source = Preamble() + QualifyFunctionParameters(TranslateLines(kernels));
	}
	catch (const std::exception& e)
	{
		result.error = e.what();
	}

	return result;
}
}
