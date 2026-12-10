#include "EKInternal.h"

namespace ek
{
namespace
{
using XformD = EmberNs::Xform<double>;
using VariationD = EmberNs::Variation<double>;

const char* prefixFor(VariationKind kind)
{
	switch (kind)
	{
		case VariationKind::pre: return "pre_";
		case VariationKind::post: return "post_";
		default: return "";
	}
}

VariationKind kindOf(const VariationD& variation)
{
	switch (variation.VarType())
	{
		case EmberNs::eVariationType::VARTYPE_PRE: return VariationKind::pre;
		case EmberNs::eVariationType::VARTYPE_POST: return VariationKind::post;
		default: return VariationKind::normal;
	}
}

std::string baseName(const std::string& fullName, VariationKind kind)
{
	const std::string prefix = prefixFor(kind);
	return fullName.rfind(prefix, 0) == 0 ? fullName.substr(prefix.size()) : fullName;
}

std::string paramBaseName(const std::string& paramName, const std::string& variationName)
{
	const auto prefix = variationName + "_";
	return paramName.rfind(prefix, 0) == 0 ? paramName.substr(prefix.size()) : paramName;
}

Affine toAffine(const EmberNs::Affine2D<double>& affine)
{
	return { affine.A(), affine.B(), affine.C(), affine.D(), affine.E(), affine.F() };
}

void assign(EmberNs::Affine2D<double>& target, const Affine& affine)
{
	target.A(affine.a);
	target.B(affine.b);
	target.C(affine.c);
	target.D(affine.d);
	target.E(affine.e);
	target.F(affine.f);
}

VariationParamList paramsOf(const VariationD& variation)
{
	VariationParamList result;
	auto parametric = dynamic_cast<const EmberNs::ParametricVariation<double>*>(&variation);

	if (!parametric)
		return result;

	for (std::size_t i = 0; i < parametric->ParamCount(); i++)
	{
		const auto& param = parametric->Params()[i];

		if (!param.IsPrecalc())
			result.push_back({ paramBaseName(param.Name(), variation.Name()), param.ParamVal(), param.Def(), param.Min(), param.Max() });
	}

	return result;
}

VariationInfo infoOf(const VariationD& variation)
{
	const auto kind = kindOf(variation);
	return { baseName(variation.Name(), kind), kind, variation.m_Weight, paramsOf(variation) };
}

XformInfo infoOf(const XformD& xform, bool isFinal, std::size_t xaosCount)
{
	XformInfo info { isFinal, xform.m_Weight, xform.m_ColorX, xform.m_ColorSpeed, xform.m_Opacity, xform.m_DirectColor, toAffine(xform.m_Affine), toAffine(xform.m_Post), {}, {} };

	for (std::size_t i = 0; i < xform.TotalVariationCount(); i++)
		if (auto variation = xform.GetVariation(i))
			info.variations.push_back(infoOf(*variation));

	for (std::size_t i = 0; !isFinal && i < xaosCount; i++)
		info.xaos.push_back(xform.Xaos(i));

	return info;
}

VariationD* findVariation(XformD& xform, const std::string& name, VariationKind kind)
{
	const auto fullName = prefixFor(kind) + name;

	for (std::size_t i = 0; i < xform.TotalVariationCount(); i++)
		if (auto variation = xform.GetVariation(i); variation && variation->Name() == fullName)
			return variation;

	return nullptr;
}

XformD defaultXform()
{
	XformD xform;
	xform.m_Weight = 0.25;
	xform.m_ColorX = 0;

	if (auto linear = EmberNs::VariationList<double>::Instance()->GetVariationCopy("linear", 1))
		xform.AddVariation(linear);

	return xform;
}

void setField(XformD& xform, XformField field, double value)
{
	switch (field)
	{
		case XformField::weight: xform.m_Weight = std::max(0.0, value); break;
		case XformField::colorIndex: xform.m_ColorX = std::clamp(value, 0.0, 1.0); break;
		case XformField::colorSpeed: xform.m_ColorSpeed = value; break;
		case XformField::opacity: xform.m_Opacity = std::clamp(value, 0.0, 1.0); break;
		case XformField::directColor: xform.m_DirectColor = value; break;
	}

	xform.CacheColorVals();
}
}

static XformD* xformAt(EmberNs::Ember<double>& ember, int index)
{
	if (index < 0)
		return nullptr;

	return ember.GetTotalXform(static_cast<std::size_t>(index));
}

XformInfoList Flame::xforms() const
{
	XformInfoList result;
	const auto& ember = m_Impl->ember;
	const auto count = ember.XformCount();

	for (std::size_t i = 0; i < count; i++)
		result.push_back(infoOf(*ember.GetXform(i), false, count));

	if (ember.UseFinalXform())
		result.push_back(infoOf(*ember.FinalXform(), true, 0));

	return result;
}

bool Flame::setXformField(int index, XformField field, double value)
{
	auto xform = xformAt(mutableImpl().ember, index);

	if (!xform)
		return false;

	setField(*xform, field, value);
	return true;
}

bool Flame::setAffine(int index, AffineKind kind, const Affine& affine)
{
	auto xform = xformAt(mutableImpl().ember, index);

	if (!xform)
		return false;

	assign(kind == AffineKind::pre ? xform->m_Affine : xform->m_Post, affine);
	return true;
}

bool Flame::addVariation(int index, const std::string& name, VariationKind kind, double weight)
{
	auto xform = xformAt(mutableImpl().ember, index);

	if (!xform || findVariation(*xform, name, kind))
		return false;

	auto variation = EmberNs::VariationList<double>::Instance()->GetVariationCopy(prefixFor(kind) + name, weight);
	return variation && xform->AddVariation(variation);
}

bool Flame::removeVariation(int index, const std::string& name, VariationKind kind)
{
	auto xform = xformAt(mutableImpl().ember, index);
	auto variation = xform ? findVariation(*xform, name, kind) : nullptr;
	return variation && xform->DeleteVariationById(variation->VariationId());
}

bool Flame::setVariationWeight(int index, const std::string& name, VariationKind kind, double weight)
{
	auto xform = xformAt(mutableImpl().ember, index);
	auto variation = xform ? findVariation(*xform, name, kind) : nullptr;

	if (!variation)
		return false;

	variation->m_Weight = weight;
	return true;
}

bool Flame::setVariationParam(int index, const std::string& name, VariationKind kind, const std::string& param, double value)
{
	auto xform = xformAt(mutableImpl().ember, index);
	auto variation = xform ? findVariation(*xform, name, kind) : nullptr;
	auto parametric = dynamic_cast<EmberNs::ParametricVariation<double>*>(variation);

	if (!parametric)
		return false;

	const auto fullName = variation->Name() + "_" + param;
	return parametric->SetParamVal(fullName.c_str(), value);
}

bool Flame::setXaos(int from, int to, double value)
{
	auto& ember = mutableImpl().ember;
	const auto count = static_cast<int>(ember.XformCount());

	if (from < 0 || to < 0 || from >= count || to >= count)
		return false;

	ember.GetXform(static_cast<std::size_t>(from))->SetXaos(static_cast<std::size_t>(to), std::max(0.0, value));
	return true;
}

int Flame::addXform()
{
	auto& ember = mutableImpl().ember;
	ember.AddXform(defaultXform());
	return static_cast<int>(ember.XformCount()) - 1;
}

int Flame::duplicateXform(int index)
{
	auto& ember = mutableImpl().ember;

	if (index < 0 || index >= static_cast<int>(ember.XformCount()))
		return -1;

	const XformD copy = *ember.GetXform(static_cast<std::size_t>(index));
	ember.AddXform(copy);
	return static_cast<int>(ember.XformCount()) - 1;
}

bool Flame::deleteXform(int index)
{
	auto& ember = mutableImpl().ember;
	const auto count = static_cast<int>(ember.XformCount());

	if (index == count && ember.UseFinalXform())
	{
		ember.SetFinalXform(XformD());
		return true;
	}

	return index >= 0 && index < count && count > 1 && ember.DeleteXform(static_cast<std::size_t>(index));
}

bool Flame::addFinalXform()
{
	auto& ember = mutableImpl().ember;

	if (ember.UseFinalXform())
		return false;

	ember.SetFinalXform(defaultXform());
	return true;
}

int Flame::appendXformFrom(const Flame& source, int index)
{
	auto sourceEmber = source.impl().ember;
	auto xform = xformAt(sourceEmber, index);

	if (!xform)
		return -1;

	const XformD copy = *xform;
	auto& ember = mutableImpl().ember;

	if (index == static_cast<int>(sourceEmber.XformCount()))
	{
		ember.SetFinalXform(copy);
		return static_cast<int>(ember.XformCount());
	}

	ember.AddXform(copy);
	return static_cast<int>(ember.XformCount()) - 1;
}

CatalogEntryList variationCatalog()
{
	CatalogEntryList result;
	auto list = EmberNs::VariationList<double>::Instance();

	for (std::size_t i = 0; i < list->Size(); i++)
	{
		auto variation = list->GetVariation(i);

		if (variation && variation->VarType() == EmberNs::eVariationType::VARTYPE_REG)
			result.push_back({ variation->Name(), static_cast<int>(paramsOf(*variation).size()) });
	}

	return result;
}
}
