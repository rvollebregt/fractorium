#include "EKInternal.h"
#include "SheepTools.h"

namespace ek
{
namespace
{
using Sheep = EmberNs::SheepTools<double, float>;

Sheep& sheep()
{
	static Sheep tools(enginePalettePath(), new EmberNs::Renderer<double, float>());
	return tools;
}

std::mutex& sheepMutex()
{
	static std::mutex mutex;
	return mutex;
}

EmberNs::QTIsaac<ISAAC_SIZE, ISAAC_INT>& random()
{
	static EmberNs::QTIsaac<ISAAC_SIZE, ISAAC_INT> generator(ISAAC_INT(std::time(nullptr)), ISAAC_INT(std::clock()), ISAAC_INT(42));
	return generator;
}

Flame wrap(EmberNs::Ember<double> ember)
{
	return Flame(std::make_shared<FlameImpl>(FlameImpl { std::move(ember) }));
}
}

bool Flame::flatten()
{
	return mutableImpl().ember.Flatten(EmberNs::XmlToEmber<double>::m_FlattenNames);
}

bool Flame::unflatten()
{
	return mutableImpl().ember.Unflatten();
}

void Flame::addSymmetry(int symmetry)
{
	std::lock_guard lock(sheepMutex());
	mutableImpl().ember.AddSymmetry(symmetry, random());
}

Flame randomFlame(int width, int height)
{
	std::lock_guard lock(sheepMutex());
	EmberNs::Ember<double> ember;
	std::vector<EmberNs::eVariationId> variations;
	const auto symmetry = static_cast<intmax_t>(random().Frand<double>(-2, 2));
	sheep().Random(ember, variations, symmetry, 0, 8);
	ember.SetSizeAndAdjustScale(static_cast<std::size_t>(std::max(width, 1)), static_cast<std::size_t>(std::max(height, 1)), false, EmberNs::eScaleType::SCALE_WIDTH);
	ember.m_Quality = 1000;
	ember.m_Supersample = 2;
	ember.m_Name = "Random flame";
	return wrap(std::move(ember));
}

Flame mutatedFlame(const Flame& flame, MutationMode mode)
{
	std::lock_guard lock(sheepMutex());
	auto ember = flame.impl().ember;
	std::vector<EmberNs::eVariationId> variations;
	sheep().Mutate(ember, static_cast<EmberNs::eMutateMode>(static_cast<int>(mode)), variations, 0, 0.1, 8);
	return wrap(std::move(ember));
}

Flame crossedFlame(const Flame& first, const Flame& second, CrossMode mode)
{
	std::lock_guard lock(sheepMutex());
	auto a = first.impl().ember;
	auto b = second.impl().ember;
	EmberNs::Ember<double> result;
	sheep().Cross(a, b, result, static_cast<EmberNs::eCrossMode>(static_cast<int>(mode)));
	return wrap(std::move(result));
}

FlameList rotationSequence(const Flame& flame, int frames, bool clockwise)
{
	std::lock_guard lock(sheepMutex());
	FlameList result;
	auto ember = flame.impl().ember;
	const auto count = std::max(frames, 1);

	for (int frame = 0; frame < count; frame++)
	{
		EmberNs::Ember<double> rotated;
		sheep().Loop(ember, rotated, static_cast<double>(frame) / count, clockwise);
		rotated.m_Name = ember.m_Name + " " + std::to_string(frame + 1);
		result.push_back(wrap(std::move(rotated)));
	}

	return result;
}
}
