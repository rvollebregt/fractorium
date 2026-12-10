#include "EmberPch.h"
#include "InkStyle.h"

namespace EmberNs
{
namespace
{
constexpr float LogOffset = 0.02f;

struct InkImage
{
	size_t width;
	size_t height;
	std::vector<v4F> buckets;
	std::vector<float> levels;
};

float Smoothstep(float edge0, float edge1, float x)
{
	if (edge1 <= edge0)
		return x >= edge1 ? 1.0f : 0.0f;

	const auto t = std::clamp((x - edge0) / (edge1 - edge0), 0.0f, 1.0f);
	return t * t * (3.0f - 2.0f * t);
}

float Percentile(const std::vector<float>& levels, float fraction)
{
	std::vector<float> values;
	values.reserve(levels.size());

	for (auto value : levels)
		if (value > 0)
			values.push_back(value);

	if (values.empty())
		return 1.0f;

	const auto index = static_cast<size_t>(fraction * static_cast<float>(values.size() - 1));
	std::nth_element(values.begin(), values.begin() + static_cast<std::ptrdiff_t>(index), values.end());
	return std::max(values[index], 1e-6f);
}

void BlurLine(const std::vector<float>& in, std::vector<float>& out, size_t start, size_t stride, size_t count, size_t radius)
{
	double sum = 0;
	size_t n = 0;

	for (size_t i = 0; i < std::min(count, radius + 1); i++, n++)
		sum += in[start + i * stride];

	for (size_t i = 0; i < count; i++)
	{
		out[start + i * stride] = static_cast<float>(sum / static_cast<double>(n));

		if (i + radius + 1 < count)
		{
			sum += in[start + (i + radius + 1) * stride];
			n++;
		}

		if (i >= radius)
		{
			sum -= in[start + (i - radius) * stride];
			n--;
		}
	}
}

std::vector<float> Blur(std::vector<float> values, size_t width, size_t height, size_t radius)
{
	std::vector<float> temp(values.size());

	for (int pass = 0; pass < 2; pass++)
	{
		for (size_t row = 0; row < height; row++)
			BlurLine(values, temp, row * width, 1, width, radius);

		for (size_t column = 0; column < width; column++)
			BlurLine(temp, values, column, width, height, radius);
	}

	return values;
}

std::vector<v4F> BlurBuckets(const std::vector<v4F>& buckets, size_t width, size_t height, size_t radius)
{
	std::vector<v4F> blurred(buckets.size());

	for (glm::length_t c = 0; c < 4; c++)
	{
		std::vector<float> channel(buckets.size());

		for (size_t i = 0; i < buckets.size(); i++)
			channel[i] = buckets[i][c];

		channel = Blur(std::move(channel), width, height, radius);

		for (size_t i = 0; i < buckets.size(); i++)
			blurred[i][c] = channel[i];
	}

	return blurred;
}

std::vector<float> ExposedLevels(const InkStyle& style, const std::vector<v4F>& buckets, float brightness)
{
	std::vector<float> levels(buckets.size(), 0.0f);
	const auto unit = 1.0f / std::max(brightness, 1e-6f);

	for (size_t i = 0; i < buckets.size(); i++)
		levels[i] = buckets[i].a > 0 ? std::sqrt(buckets[i].a * unit) : 0.0f;

	const auto reference = style.m_AutoExposure ? Percentile(levels, 0.99f) : 1.0f;
	const auto scale = std::pow(2.0f, -style.m_Exposure) / reference;

	for (auto& level : levels)
		level *= scale;

	return levels;
}

void SmoothSparseAreas(const InkStyle& style, InkImage& image)
{
	if (style.m_Smoothing <= 0)
		return;

	const auto radius = std::max<size_t>(1, image.width / 320);
	const auto blurredLevels = Blur(image.levels, image.width, image.height, radius);
	const auto blurredBuckets = BlurBuckets(image.buckets, image.width, image.height, radius);

	for (size_t i = 0; i < image.levels.size(); i++)
	{
		const auto weight = style.m_Smoothing * (1.0f - Smoothstep(0.02f, 0.3f, blurredLevels[i]));
		image.levels[i] += (blurredLevels[i] - image.levels[i]) * weight;
		image.buckets[i] += (blurredBuckets[i] - image.buckets[i]) * weight;
	}
}

void ApplyDefinition(const InkStyle& style, InkImage& image)
{
	if (style.m_Definition == 0)
		return;

	std::vector<float> logs(image.levels.size());

	for (size_t i = 0; i < logs.size(); i++)
		logs[i] = std::log(image.levels[i] + LogOffset);

	const auto blurred = Blur(logs, image.width, image.height, std::max<size_t>(2, image.width / 60));

	for (size_t i = 0; i < logs.size(); i++)
		image.levels[i] = std::max(0.0f, std::exp(logs[i] + style.m_Definition * (logs[i] - blurred[i])) - LogOffset);
}

std::array<float, 3> AverageColor(const v4F& bucket)
{
	if (bucket.a <= 0)
		return { 1.0f, 1.0f, 1.0f };

	return { std::clamp(bucket.r / bucket.a, 0.02f, 1.0f), std::clamp(bucket.g / bucket.a, 0.02f, 1.0f), std::clamp(bucket.b / bucket.a, 0.02f, 1.0f) };
}

std::array<float, 3> GlowHueColor(const std::array<float, 3>& color)
{
	const auto peak = std::max({ color[0], color[1], color[2] });
	return { color[0] / peak, color[1] / peak, color[2] / peak };
}

std::array<float, 3> InkColor(const InkStyle& style, const v4F& bucket)
{
	const auto average = AverageColor(bucket);
	return style.m_ColorSource == eInkColorSource::GLOW_HUE ? GlowHueColor(average) : average;
}

float GrainNoise(size_t x, size_t y)
{
	auto h = static_cast<uint32_t>(x * 374761393u + y * 668265263u);
	h = (h ^ (h >> 13)) * 1274126177u;
	return static_cast<float>((h ^ (h >> 16)) & 0xFFFF) / 65535.0f;
}

v4F InkPixel(const InkStyle& style, const v4F& bucket, float level, float grain)
{
	const auto visible = level * Smoothstep(style.m_PaperThreshold * 0.5f, style.m_PaperThreshold * 1.5f, level);
	const auto coverage = std::pow(visible, 1.0f / (1.0f + 2.5f * style.m_Faint)) * grain;
	const auto thickness = coverage;
	const auto core = style.m_Cores * 1.5f * Smoothstep(0.85f, 1.6f, visible);
	const auto ink = InkColor(style, bucket);
	v4F out(1, 1, 1, 1);

	for (glm::length_t c = 0; c < 3; c++)
		out[c] = std::clamp(style.m_Paper[c] * std::pow(ink[c], thickness) * std::exp(-core), 0.0f, 1.0f);

	return out;
}
}

void ApplyInkStyle(const InkStyle& style, const std::vector<v4F>& source, v4F* pixels, size_t width, size_t height, float brightness)
{
	InkImage image { width, height, source, ExposedLevels(style, source, brightness) };
	SmoothSparseAreas(style, image);
	ApplyDefinition(style, image);

	for (size_t i = 0; i < image.levels.size(); i++)
	{
		const auto grain = 1.0f + style.m_Grain * (GrainNoise(i % width, i / width) - 0.5f) * 1.2f;
		pixels[i] = InkPixel(style, image.buckets[i], image.levels[i], grain);
	}
}
}
