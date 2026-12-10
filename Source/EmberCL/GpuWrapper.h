#pragma once

#include "EmberCLPch.h"

namespace EmberCLns
{
enum class eGpuBackend : et { OPENCL, METAL };

enum class eGpuImageAccess : et { READ_ONLY, WRITE_ONLY };

class EMBERCL_API GpuWrapper : public EmberReport
{
public:
	virtual ~GpuWrapper() = default;
	virtual bool Init(size_t platformIndex, size_t deviceIndex, bool shared = false) = 0;

	virtual bool AddProgram(const string& name, const string& program, const string& entryPoint, bool doublePrecision) = 0;
	virtual void ClearPrograms() = 0;
	virtual int FindKernelIndex(const string& name) = 0;
	virtual bool RunKernel(size_t kernelIndex, size_t totalGridWidth, size_t totalGridHeight, size_t totalGridDepth, size_t blockWidth, size_t blockHeight, size_t blockDepth) = 0;

	virtual bool AddBuffer(const string& name, size_t size) = 0;
	virtual bool AddHostBuffer(const string& name, size_t size, void* data) = 0;
	virtual bool AddAndWriteBuffer(const string& name, void* data, size_t size) = 0;
	virtual bool WriteBuffer(const string& name, void* data, size_t size) = 0;
	virtual bool WriteBuffer(size_t bufferIndex, void* data, size_t size) = 0;
	virtual bool ReadBuffer(const string& name, void* data, size_t size) = 0;
	virtual bool ReadBuffer(size_t bufferIndex, void* data, size_t size) = 0;
	virtual int FindBufferIndex(const string& name) = 0;
	virtual size_t GetBufferSize(const string& name) = 0;
	virtual size_t GetBufferSize(size_t bufferIndex) = 0;
	virtual void ClearBuffers() = 0;

	virtual bool AddAndWriteRgbaImage(const string& name, eGpuImageAccess access, size_t width, size_t height, void* data, bool shared = false, GLuint texName = 0) = 0;
	virtual bool WriteImage2D(size_t imageIndex, bool shared, size_t width, size_t height, size_t rowPitch, void* data) = 0;
	virtual bool ReadImage(const string& name, size_t width, size_t height, size_t rowPitch, bool shared, void* data) = 0;
	virtual int FindImageIndex(const string& name, bool shared) = 0;
	virtual bool EnqueueAcquireGLObjects(const string& name) = 0;
	virtual bool EnqueueReleaseGLObjects(const string& name) = 0;

	virtual bool SetBufferArg(size_t kernelIndex, uint argIndex, const string& name) = 0;
	virtual bool SetBufferArg(size_t kernelIndex, uint argIndex, size_t bufferIndex) = 0;
	virtual bool SetImageArg(size_t kernelIndex, uint argIndex, bool shared, const string& name) = 0;
	virtual bool SetArgBytes(size_t kernelIndex, uint argIndex, const void* data, size_t size) = 0;

	template <typename T>
	bool SetArg(size_t kernelIndex, uint argIndex, T arg)
	{
		return SetArgBytes(kernelIndex, argIndex, &arg, sizeof(T));
	}

	virtual bool Ok() const = 0;
	virtual bool Shared() const = 0;
	virtual const string& DeviceName() const = 0;
	virtual size_t LocalMemSize() const = 0;
	virtual size_t GlobalMemSize() const = 0;
	virtual size_t MaxAllocSize() const = 0;
	virtual size_t WarpSize() = 0;
	virtual eGpuBackend Backend() const = 0;
};

using GpuWrapperFactory = std::function<unique_ptr<GpuWrapper>()>;

class EMBERCL_API GpuBackends
{
public:
	static void Register(eGpuBackend backend, GpuWrapperFactory factory);
	static bool Available(eGpuBackend backend);
	static unique_ptr<GpuWrapper> Create(eGpuBackend backend);
};
}
