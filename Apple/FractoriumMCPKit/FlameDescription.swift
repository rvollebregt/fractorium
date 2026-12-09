import FractoriumCore

struct FlameSummary: Encodable {
    let name: String
    let size: String
    let transforms: String
    let variations: [String]
    let palette: String

    init(flame: Flame) {
        name = flame.name
        size = "\(flame.width)x\(flame.height)"
        transforms = flame.structureSummary
        variations = Array(Set(flame.xforms.flatMap { $0.variations.map(\.name) })).sorted()
        palette = flame.palette.name
    }
}

struct FlameDescription: Encodable {
    struct XformDescription: Encodable {
        let index: Int
        let isFinal: Bool
        let fields: [String: Double]
        let preAffine: [String: Double]
        let postAffine: [String: Double]
        let variations: [VariationDescription]
        let xaos: [Double]
    }

    struct VariationDescription: Encodable {
        let name: String
        let kind: String
        let weight: Double
        let parameters: [String: Double]
    }

    let name: String
    let width: Int
    let height: Int
    let parameters: [String: Double]
    let palette: String
    let ink: InkDescription
    let xforms: [XformDescription]

    init(flame: Flame) {
        name = flame.name
        width = flame.width
        height = flame.height
        parameters = Dictionary(uniqueKeysWithValues: FlameParameter.allCases.map { (String(describing: $0), flame[$0]) })
        palette = flame.palette.name
        ink = InkDescription(style: flame.ink)
        xforms = flame.xforms.enumerated().map { Self.describe($1, index: $0) }
    }

    private static func describe(_ xform: Xform, index: Int) -> XformDescription {
        XformDescription(
            index: index, isFinal: xform.isFinal,
            fields: Dictionary(uniqueKeysWithValues: XformField.allCases.map { (String(describing: $0), xform.value(of: $0)) }),
            preAffine: affine(xform.preAffine), postAffine: affine(xform.postAffine),
            variations: xform.variations.map {
                VariationDescription(name: $0.name, kind: $0.kind.rawValue, weight: $0.weight,
                                     parameters: Dictionary(uniqueKeysWithValues: $0.parameters.map { ($0.name, $0.value) }))
            },
            xaos: xform.xaos)
    }

    static func affine(_ affine: Affine) -> [String: Double] {
        ["a": affine.a, "b": affine.b, "c": affine.c, "d": affine.d, "e": affine.e, "f": affine.f]
    }
}
