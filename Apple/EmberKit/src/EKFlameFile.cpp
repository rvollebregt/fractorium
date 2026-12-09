#include "EKInternal.h"

namespace ek
{
namespace
{
LoadResult toLoadResult(std::vector<EmberNs::Ember<double>>& embers)
{
	if (embers.empty())
		return { false, "The file contains no flames.", {} };

	LoadResult result { true, "", {} };
	result.flames.reserve(embers.size());

	for (auto& ember : embers)
		result.flames.emplace_back(std::make_shared<FlameImpl>(FlameImpl { std::move(ember) }));

	return result;
}

LoadResult parseFailure(EmberNs::XmlToEmber<double>& parser, const std::string& source)
{
	return { false, "Could not parse " + source + ": " + parser.ErrorReportString(), {} };
}
}

LoadResult FlameFile::load(const std::string& path)
{
	try
	{
		EmberNs::XmlToEmber<double> parser;
		std::vector<EmberNs::Ember<double>> embers;

		if (!parser.Parse(path.c_str(), embers, true))
			return parseFailure(parser, path);

		return toLoadResult(embers);
	}
	catch (const std::exception& e)
	{
		return { false, e.what(), {} };
	}
}

LoadResult FlameFile::loadXml(const std::string& xml)
{
	try
	{
		EmberNs::XmlToEmber<double> parser;
		std::vector<EmberNs::Ember<double>> embers;
		std::string buffer = xml;

		if (!parser.Parse(reinterpret_cast<std::byte*>(buffer.data()), "memory", embers, true))
			return parseFailure(parser, "XML");

		return toLoadResult(embers);
	}
	catch (const std::exception& e)
	{
		return { false, e.what(), {} };
	}
}

std::string FlameFile::toXml(const FlameList& flames)
{
	try
	{
		EmberNs::EmberToXml<double> writer;
		std::string xml = "<flames>\n";

		for (const auto& flame : flames)
		{
			auto ember = flame.impl().ember;
			xml += writer.ToString(ember, "", 0, false, true);
		}

		return xml + "</flames>\n";
	}
	catch (const std::exception&)
	{
		return "";
	}
}

Status FlameFile::save(const std::string& path, const FlameList& flames)
{
	try
	{
		EmberNs::EmberToXml<double> writer;
		std::vector<EmberNs::Ember<double>> embers;

		for (const auto& flame : flames)
			embers.push_back(flame.impl().ember);

		if (!writer.Save(path, embers, 0, false, true, false, true, true))
			return { false, "Could not write " + path };

		return { true, "" };
	}
	catch (const std::exception& e)
	{
		return { false, e.what() };
	}
}
}
