#import <Metal/Metal.h>

#include "MetalWrapper.h"
#include "MetalKernelTranslator.h"

namespace EmberMetalNs
{
using EmberCLns::eGpuBackend;
using EmberCLns::eGpuImageAccess;

namespace
{
constexpr size_t RgbaFloatPixelSize = sizeof(float) * 4;
constexpr size_t LibraryCacheLimit = 64;

struct MetalBuffer
{
	string name;
	id<MTLBuffer> buffer = nil;
	size_t size = 0;
};

struct MetalImage
{
	string name;
	id<MTLTexture> texture = nil;
};

enum class BindingKind { None, Buffer, Bytes, Texture };

struct ArgumentBinding
{
	BindingKind kind = BindingKind::None;
	id<MTLBuffer> buffer = nil;
	id<MTLTexture> texture = nil;
	std::vector<std::uint8_t> bytes;
};

struct MetalKernel
{
	string name;
	id<MTLComputePipelineState> pipeline = nil;
	MetalKernelEntry entry;
	std::vector<ArgumentBinding> bindings;
};

class LibraryCache
{
public:
	id<MTLLibrary> Find(const string& source)
	{
		std::lock_guard<std::mutex> lock(m_Mutex);
		const auto found = m_Libraries.find(source);
		return found == m_Libraries.end() ? nil : found->second;
	}

	void Store(const string& source, id<MTLLibrary> library)
	{
		std::lock_guard<std::mutex> lock(m_Mutex);

		if (m_Libraries.size() >= LibraryCacheLimit)
			m_Libraries.clear();

		m_Libraries[source] = library;
	}

private:
	std::mutex m_Mutex;
	std::unordered_map<string, id<MTLLibrary>> m_Libraries;
};

LibraryCache& SharedLibraryCache()
{
	static LibraryCache cache;
	return cache;
}

string Utf8(NSString* text)
{
	return text ? string(text.UTF8String) : string();
}
}

struct MetalWrapper::Impl
{
	id<MTLDevice> device = nil;
	id<MTLCommandQueue> queue = nil;
	std::vector<MetalKernel> kernels;
	std::vector<MetalBuffer> buffers;
	std::vector<MetalImage> images;

	id<MTLLibrary> CompileLibrary(const string& source, string& error)
	{
		if (auto cached = SharedLibraryCache().Find(source))
			return cached;

		NSError* compileError = nil;
		MTLCompileOptions* options = [MTLCompileOptions new];
		options.mathMode = MTLMathModeSafe;
		id<MTLLibrary> library = [device newLibraryWithSource:[NSString stringWithUTF8String:source.c_str()] options:options error:&compileError];

		if (!library)
			error = Utf8(compileError.localizedDescription);
		else
			SharedLibraryCache().Store(source, library);

		return library;
	}

	id<MTLComputePipelineState> MakePipeline(id<MTLLibrary> library, const string& entryPoint, string& error)
	{
		id<MTLFunction> function = [library newFunctionWithName:[NSString stringWithUTF8String:entryPoint.c_str()]];

		if (!function)
		{
			error = "Kernel entry point not found: " + entryPoint;
			return nil;
		}

		NSError* pipelineError = nil;
		id<MTLComputePipelineState> pipeline = [device newComputePipelineStateWithFunction:function error:&pipelineError];

		if (!pipeline)
			error = Utf8(pipelineError.localizedDescription);

		return pipeline;
	}

	void StoreKernel(MetalKernel kernel)
	{
		for (auto& existing : kernels)
		{
			if (existing.name == kernel.name)
			{
				existing = std::move(kernel);
				return;
			}
		}

		kernels.push_back(std::move(kernel));
	}

	ArgumentBinding* Binding(size_t kernelIndex, uint argIndex)
	{
		if (kernelIndex >= kernels.size() || argIndex >= kernels[kernelIndex].bindings.size())
			return nullptr;

		return &kernels[kernelIndex].bindings[argIndex];
	}

	id<MTLBuffer> MakeBuffer(size_t size)
	{
		return [device newBufferWithLength:std::max<size_t>(size, 1) options:MTLResourceStorageModeShared];
	}

	id<MTLTexture> MakeTexture(size_t width, size_t height)
	{
		MTLTextureDescriptor* descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA32Float width:std::max<size_t>(width, 1) height:std::max<size_t>(height, 1) mipmapped:NO];
		descriptor.usage = MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite;
		descriptor.storageMode = MTLStorageModeShared;
		return [device newTextureWithDescriptor:descriptor];
	}

	void StoreBuffer(int index, const MetalBuffer& buffer)
	{
		if (index >= 0)
			buffers[size_t(index)] = buffer;
		else
			buffers.push_back(buffer);
	}

	void EncodeDispatch(id<MTLCommandBuffer> commands, const MetalKernel& kernel, MTLSize groups, MTLSize threadsPerGroup, string& error)
	{
		id<MTLComputeCommandEncoder> encoder = [commands computeCommandEncoder];
		[encoder setComputePipelineState:kernel.pipeline];

		if (EncodeArguments(encoder, kernel, error))
			[encoder dispatchThreadgroups:groups threadsPerThreadgroup:threadsPerGroup];

		[encoder endEncoding];
	}

	bool EncodeArguments(id<MTLComputeCommandEncoder> encoder, const MetalKernel& kernel, string& error)
	{
		for (size_t i = 0; i < kernel.entry.arguments.size(); i++)
		{
			const auto& argument = kernel.entry.arguments[i];
			const auto& binding = kernel.bindings[i];

			if (binding.kind == BindingKind::Texture)
				[encoder setTexture:binding.texture atIndex:argument.index];
			else if (binding.kind == BindingKind::Buffer)
				[encoder setBuffer:binding.buffer offset:0 atIndex:argument.index];
			else if (binding.kind == BindingKind::Bytes)
				[encoder setBytes:binding.bytes.data() length:binding.bytes.size() atIndex:argument.index];
			else
			{
				error = "Argument " + argument.name + " of kernel " + kernel.name + " is not set";
				return false;
			}
		}

		return true;
	}
};

MetalWrapper::MetalWrapper()
	: m_Impl(std::make_unique<Impl>())
{
}

MetalWrapper::~MetalWrapper() = default;

bool MetalWrapper::Init(size_t, size_t, bool)
{
	@autoreleasepool
	{
		m_Impl->device = MTLCreateSystemDefaultDevice();

		if (!m_Impl->device)
		{
			AddToReport("No Metal device is available.");
			return false;
		}

		m_Impl->queue = [m_Impl->device newCommandQueue];
		m_DeviceName = Utf8(m_Impl->device.name);
		return m_Impl->queue != nil;
	}
}

bool MetalWrapper::AddProgram(const string& name, const string& program, const string& entryPoint, bool)
{
	@autoreleasepool
	{
		const auto translated = MetalKernelTranslator::Translate(program);
		const auto entry = translated.Entry(entryPoint);
		string error = translated.error;
		id<MTLLibrary> library = translated.Ok() ? m_Impl->CompileLibrary(translated.source, error) : nil;
		id<MTLComputePipelineState> pipeline = library ? m_Impl->MakePipeline(library, entryPoint, error) : nil;

		if (!pipeline || !entry)
		{
			AddToReport("Building Metal program " + name + " failed: " + (error.empty() ? "entry point " + entryPoint + " not found" : error));
			return false;
		}

		MetalKernel kernel { name, pipeline, *entry, std::vector<ArgumentBinding>(entry->arguments.size()) };
		m_Impl->StoreKernel(std::move(kernel));
		return true;
	}
}

void MetalWrapper::ClearPrograms()
{
	m_Impl->kernels.clear();
}

int MetalWrapper::FindKernelIndex(const string& name)
{
	for (size_t i = 0; i < m_Impl->kernels.size(); i++)
		if (m_Impl->kernels[i].name == name)
			return int(i);

	return -1;
}

bool MetalWrapper::RunKernel(size_t kernelIndex, size_t totalGridWidth, size_t totalGridHeight, size_t totalGridDepth, size_t blockWidth, size_t blockHeight, size_t blockDepth)
{
	if (!Ok() || kernelIndex >= m_Impl->kernels.size())
		return false;

	@autoreleasepool
	{
		const auto& kernel = m_Impl->kernels[kernelIndex];
		const auto groups = MTLSizeMake((totalGridWidth + blockWidth - 1) / blockWidth, (totalGridHeight + blockHeight - 1) / blockHeight, (totalGridDepth + blockDepth - 1) / blockDepth);
		id<MTLCommandBuffer> commands = [m_Impl->queue commandBuffer];
		string error;
		m_Impl->EncodeDispatch(commands, kernel, groups, MTLSizeMake(blockWidth, blockHeight, blockDepth), error);
		[commands commit];
		[commands waitUntilCompleted];

		if (commands.status == MTLCommandBufferStatusError)
			error = "Metal kernel " + kernel.name + " failed: " + Utf8(commands.error.localizedDescription);

		if (!error.empty())
			AddToReport(error);

		return error.empty();
	}
}

bool MetalWrapper::AddBuffer(const string& name, size_t size)
{
	if (!Ok())
		return false;

	const auto index = FindBufferIndex(name);

	if (index >= 0 && m_Impl->buffers[index].size == size)
		return true;

	@autoreleasepool
	{
		if (index >= 0)
			m_Impl->buffers[index].buffer = nil;

		MetalBuffer buffer { name, m_Impl->MakeBuffer(size), size };

		if (!buffer.buffer)
		{
			AddToReport("Allocating Metal buffer " + name + " of " + std::to_string(size) + " bytes failed.");
			return false;
		}

		m_Impl->StoreBuffer(index, buffer);
		return true;
	}
}

bool MetalWrapper::AddHostBuffer(const string& name, size_t size, void* data)
{
	return AddAndWriteBuffer(name, data, size);
}

bool MetalWrapper::AddAndWriteBuffer(const string& name, void* data, size_t size)
{
	return AddBuffer(name, size) && WriteBuffer(name, data, size);
}

bool MetalWrapper::WriteBuffer(const string& name, void* data, size_t size)
{
	const auto index = FindBufferIndex(name);
	return index >= 0 && WriteBuffer(size_t(index), data, size);
}

bool MetalWrapper::WriteBuffer(size_t bufferIndex, void* data, size_t size)
{
	if (!Ok() || bufferIndex >= m_Impl->buffers.size() || m_Impl->buffers[bufferIndex].size != size)
		return false;

	if (size && data)
		std::memcpy(m_Impl->buffers[bufferIndex].buffer.contents, data, size);

	return true;
}

bool MetalWrapper::ReadBuffer(const string& name, void* data, size_t size)
{
	const auto index = FindBufferIndex(name);
	return index >= 0 && ReadBuffer(size_t(index), data, size);
}

bool MetalWrapper::ReadBuffer(size_t bufferIndex, void* data, size_t size)
{
	if (!Ok() || bufferIndex >= m_Impl->buffers.size() || m_Impl->buffers[bufferIndex].size != size)
		return false;

	if (size && data)
		std::memcpy(data, m_Impl->buffers[bufferIndex].buffer.contents, size);

	return true;
}

int MetalWrapper::FindBufferIndex(const string& name)
{
	for (size_t i = 0; i < m_Impl->buffers.size(); i++)
		if (m_Impl->buffers[i].name == name)
			return int(i);

	return -1;
}

size_t MetalWrapper::GetBufferSize(const string& name)
{
	const auto index = FindBufferIndex(name);
	return index >= 0 ? GetBufferSize(size_t(index)) : 0;
}

size_t MetalWrapper::GetBufferSize(size_t bufferIndex)
{
	return bufferIndex < m_Impl->buffers.size() ? m_Impl->buffers[bufferIndex].size : 0;
}

void MetalWrapper::ClearBuffers()
{
	m_Impl->buffers.clear();
}

void* MetalWrapper::BufferContents(const string& name)
{
	const auto index = FindBufferIndex(name);
	return index >= 0 ? m_Impl->buffers[index].buffer.contents : nullptr;
}

bool MetalWrapper::AddAndWriteRgbaImage(const string& name, eGpuImageAccess, size_t width, size_t height, void* data, bool, GLuint)
{
	if (!Ok())
		return false;

	@autoreleasepool
	{
		auto index = FindImageIndex(name, false);
		id<MTLTexture> existing = index >= 0 ? m_Impl->images[index].texture : nil;

		if (!existing || existing.width != std::max<size_t>(width, 1) || existing.height != std::max<size_t>(height, 1))
		{
			MetalImage image { name, m_Impl->MakeTexture(width, height) };

			if (index >= 0)
				m_Impl->images[index] = image;
			else
			{
				m_Impl->images.push_back(image);
				index = int(m_Impl->images.size()) - 1;
			}
		}

		return !data || WriteImage2D(size_t(index), false, width, height, 0, data);
	}
}

bool MetalWrapper::WriteImage2D(size_t imageIndex, bool, size_t width, size_t height, size_t, void* data)
{
	if (imageIndex >= m_Impl->images.size() || !data)
		return false;

	[m_Impl->images[imageIndex].texture replaceRegion:MTLRegionMake2D(0, 0, width, height) mipmapLevel:0 withBytes:data bytesPerRow:width * RgbaFloatPixelSize];
	return true;
}

bool MetalWrapper::ReadImage(const string& name, size_t width, size_t height, size_t, bool, void* data)
{
	const auto index = FindImageIndex(name, false);

	if (index < 0 || !data)
		return false;

	[m_Impl->images[index].texture getBytes:data bytesPerRow:width * RgbaFloatPixelSize fromRegion:MTLRegionMake2D(0, 0, width, height) mipmapLevel:0];
	return true;
}

int MetalWrapper::FindImageIndex(const string& name, bool)
{
	for (size_t i = 0; i < m_Impl->images.size(); i++)
		if (m_Impl->images[i].name == name)
			return int(i);

	return -1;
}

bool MetalWrapper::EnqueueAcquireGLObjects(const string&)
{
	return true;
}

bool MetalWrapper::EnqueueReleaseGLObjects(const string&)
{
	return true;
}

bool MetalWrapper::SetBufferArg(size_t kernelIndex, uint argIndex, const string& name)
{
	const auto index = FindBufferIndex(name);
	return index >= 0 && SetBufferArg(kernelIndex, argIndex, size_t(index));
}

bool MetalWrapper::SetBufferArg(size_t kernelIndex, uint argIndex, size_t bufferIndex)
{
	auto binding = m_Impl->Binding(kernelIndex, argIndex);

	if (!binding || bufferIndex >= m_Impl->buffers.size())
		return false;

	*binding = ArgumentBinding { BindingKind::Buffer, m_Impl->buffers[bufferIndex].buffer, nil, {} };
	return true;
}

bool MetalWrapper::SetImageArg(size_t kernelIndex, uint argIndex, bool, const string& name)
{
	auto binding = m_Impl->Binding(kernelIndex, argIndex);
	const auto index = FindImageIndex(name, false);

	if (!binding || index < 0)
		return false;

	*binding = ArgumentBinding { BindingKind::Texture, nil, m_Impl->images[index].texture, {} };
	return true;
}

bool MetalWrapper::SetArgBytes(size_t kernelIndex, uint argIndex, const void* data, size_t size)
{
	auto binding = m_Impl->Binding(kernelIndex, argIndex);

	if (!binding)
		return false;

	const auto bytes = static_cast<const std::uint8_t*>(data);
	*binding = ArgumentBinding { BindingKind::Bytes, nil, nil, std::vector<std::uint8_t>(bytes, bytes + size) };
	return true;
}

bool MetalWrapper::Ok() const
{
	return m_Impl->device != nil && m_Impl->queue != nil;
}

bool MetalWrapper::Shared() const
{
	return false;
}

const string& MetalWrapper::DeviceName() const
{
	return m_DeviceName;
}

size_t MetalWrapper::LocalMemSize() const
{
	return m_Impl->device ? size_t(m_Impl->device.maxThreadgroupMemoryLength) : 0;
}

size_t MetalWrapper::GlobalMemSize() const
{
	return m_Impl->device ? size_t(m_Impl->device.recommendedMaxWorkingSetSize) : 0;
}

size_t MetalWrapper::MaxAllocSize() const
{
	return m_Impl->device ? size_t(m_Impl->device.maxBufferLength) : 0;
}

size_t MetalWrapper::WarpSize()
{
	return 32;
}

eGpuBackend MetalWrapper::Backend() const
{
	return eGpuBackend::METAL;
}

bool MetalWrapper::DeviceAvailable()
{
	@autoreleasepool
	{
		return MTLCreateSystemDefaultDevice() != nil;
	}
}

void MetalWrapper::Register()
{
	EmberCLns::GpuBackends::Register(eGpuBackend::METAL, []() -> unique_ptr<EmberCLns::GpuWrapper> { return std::make_unique<MetalWrapper>(); });
}
}
