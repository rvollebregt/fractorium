#include "EKInternal.h"

namespace ek
{
namespace
{
using EmberD = EmberNs::Ember<double>;
using Member = double EmberD::*;

Member memberFor(FlameParameter parameter)
{
	static const std::array<Member, 16> members =
	{
		&EmberD::m_Brightness,
		&EmberD::m_Gamma,
		&EmberD::m_GammaThresh,
		&EmberD::m_Vibrancy,
		&EmberD::m_HighlightPower,
		&EmberD::m_CenterX,
		&EmberD::m_CenterY,
		&EmberD::m_PixelsPerUnit,
		&EmberD::m_Zoom,
		&EmberD::m_Rotate,
		&EmberD::m_Quality,
		nullptr,
		&EmberD::m_SpatialFilterRadius,
		&EmberD::m_MinRadDE,
		&EmberD::m_MaxRadDE,
		&EmberD::m_CurveDE
	};
	return members.at(static_cast<std::size_t>(parameter));
}
}

Flame::Flame()
	: m_Impl(std::make_shared<FlameImpl>())
{
}

Flame::Flame(std::shared_ptr<FlameImpl> impl)
	: m_Impl(std::move(impl))
{
}

std::string Flame::name() const { return m_Impl->ember.m_Name; }
void Flame::setName(const std::string& name) { mutableImpl().ember.m_Name = name; }
int Flame::width() const { return static_cast<int>(m_Impl->ember.m_FinalRasW); }
int Flame::height() const { return static_cast<int>(m_Impl->ember.m_FinalRasH); }
int Flame::xformCount() const { return static_cast<int>(m_Impl->ember.XformCount()); }
bool Flame::hasFinalXform() const { return m_Impl->ember.UseFinalXform(); }
const FlameImpl& Flame::impl() const { return *m_Impl; }

void Flame::setSize(int width, int height)
{
	const auto w = static_cast<std::size_t>(std::max(width, 1));
	const auto h = static_cast<std::size_t>(std::max(height, 1));
	mutableImpl().ember.SetSizeAndAdjustScale(w, h, false, EmberNs::eScaleType::SCALE_WIDTH);
}

double Flame::parameter(FlameParameter parameter) const
{
	if (parameter == FlameParameter::supersample)
		return static_cast<double>(m_Impl->ember.m_Supersample);

	return m_Impl->ember.*memberFor(parameter);
}

void Flame::setParameter(FlameParameter parameter, double value)
{
	auto& ember = mutableImpl().ember;

	if (parameter == FlameParameter::supersample)
		ember.m_Supersample = static_cast<std::size_t>(std::max(1.0, value));
	else
		ember.*memberFor(parameter) = value;

	if (parameter == FlameParameter::centerY)
		ember.m_RotCenterY = value;
}

std::string Flame::xml() const
{
	EmberNs::EmberToXml<double> writer;
	auto copy = m_Impl->ember;
	return writer.ToString(copy, "", 0, false, true);
}

FlameImpl& Flame::mutableImpl()
{
	if (m_Impl.use_count() > 1)
		m_Impl = std::make_shared<FlameImpl>(*m_Impl);

	return *m_Impl;
}
}
