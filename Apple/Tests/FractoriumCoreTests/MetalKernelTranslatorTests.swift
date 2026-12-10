import Foundation
import Testing
@testable import FractoriumCore

struct MetalKernelTranslatorTests {
    static func translate(_ openCL: String) -> MetalTranslation {
        KernelDiagnostics.translateToMetal(openCL)
    }

    static let kernel = """
    __kernel void Sample(
    	uint iterCount,
    	const __global float* input,
    	__constant float* settings,
    	__read_only image2d_t palette,
    	__write_only image2d_t pixels
    	)
    {
    	const sampler_t paletteSampler = CLK_NORMALIZED_COORDS_FALSE |
    		CLK_FILTER_NEAREST;
    	int2 coord;
    	float4 color = read_imagef(palette, paletteSampler, coord);
    	write_imagef(pixels, coord, color);
    }
    """

    @Test func listsKernelEntryPoints() {
        #expect(Self.translate(Self.kernel).entryPoints == ["Sample"])
    }

    @Test func bindsScalarsAndBuffersInArgumentOrder() {
        let source = Self.translate(Self.kernel).source
        #expect(source.contains("constant uint& iterCount [[buffer(0)]]"))
        #expect(source.contains("const device float* input [[buffer(1)]]"))
        #expect(source.contains("constant float* settings [[buffer(2)]]"))
    }

    @Test func bindsImagesAsTextures() {
        let source = Self.translate(Self.kernel).source
        #expect(source.contains("texture2d<float, access::read> palette [[texture(0)]]"))
        #expect(source.contains("texture2d<float, access::write> pixels [[texture(1)]]"))
        #expect(source.contains("palette.read(uint2("))
        #expect(source.contains("pixels.write(float4(color), uint2(coord));"))
        #expect(!source.contains("sampler_t"))
    }

    @Test func addsThreadPositionParameters() {
        let source = Self.translate(Self.kernel).source
        #expect(source.contains("uint3 emberThreadInGroup [[thread_position_in_threadgroup]]"))
        #expect(source.contains("uint3 emberThreadInGrid [[thread_position_in_grid]]"))
    }

    @Test func threadPositionsAreSixtyFourBit() {
        let source = Self.translate(Self.kernel).source
        #expect(source.contains("#define get_global_id(d) (size_t(emberThreadInGrid[d]))"))
        #expect(source.contains("#define get_global_size(d) (size_t(emberThreadsPerGrid[d]))"))
    }

    @Test func qualifiesPrivatePointerParameters() {
        let source = Self.translate("inline uint MwcNext(uint2* s, __constant float* table)\n{\n\treturn 0;\n}\n").source
        #expect(source.contains("inline uint MwcNext(thread uint2* s, constant float* table)"))
    }

    @Test func qualifiesParametersSpanningLines() {
        let source = Self.translate("void Pick(real_t width,\n\treal_t* al1, uint2* mwc)\n{\n}\n").source
        #expect(source.contains("void Pick(real_t width, thread real_t* al1, thread uint2* mwc)"))
    }

    @Test func leavesControlStatementsUntouched() {
        let source = Self.translate("void F(float* a)\n{\n\tif (x)\n\t{\n\t}\n\telse if ((*a) == max)\n\t{\n\t}\n}\n").source
        #expect(source.contains("else if ((*a) == max)"))
    }

    @Test func rewritesVectorLiterals() {
        let source = Self.translate("real2 v = (real2)(a, b);\nreal4 w = (float4)(c);\nreal_t s = (real_t)(d);\n").source
        #expect(source.contains("real2 v = real2(a, b);"))
        #expect(source.contains("real4 w = float4(c);"))
        #expect(source.contains("real_t s = (real_t)(d);"))
    }

    @Test func mapsAddressSpacesAndPrecision() {
        let source = Self.translate("#pragma OPENCL EXTENSION cl_khr_fp64 : enable\n__local Point swap[256];\ndouble x = 1;\n").source
        #expect(source.contains("threadgroup Point swap[256];"))
        #expect(source.contains("float x = 1;"))
        #expect(!source.contains("#pragma OPENCL"))
    }

    @Test func reportsUnbalancedKernelSignatures() {
        let result = Self.translate("__kernel void Broken(uint a\n")
        #expect(!result.ok)
        #expect(!result.error.isEmpty)
    }

    static var variationStride: Int {
        ProcessInfo.processInfo.environment["FRACTORIUM_FULL_KERNEL_CHECK"] == nil ? 15 : 1
    }

    @Test(arguments: [GpuBackend.metal, GpuBackend.openCL])
    func rendererKernelsBuild(backend: GpuBackend) throws {
        try Fixtures.startEngine()
        let report = KernelDiagnostics.buildRendererKernels(backend: backend, variationStride: Self.variationStride)
        #expect(report.failures.isEmpty, "\(report.failures.joined(separator: "\n"))")
        #expect(report.built > 20)
    }
}
