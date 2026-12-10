#pragma once

#include "GpuWrapper.h"

namespace EmberMetalNs
{
class MetalWrapper : public EmberCLns::GpuWrapper
{
public:
	MetalWrapper();
	~MetalWrapper() override;
	MetalWrapper(const MetalWrapper&) = delete;
	MetalWrapper& operator=(const MetalWrapper&) = delete;

	bool Init(size_t platformIndex, size_t deviceIndex, bool shared = false) override;

	bool AddProgram(const string& name, const string& program, const string& entryPoint, bool doublePrecision) override;
	void ClearPrograms() override;
	int FindKernelIndex(const string& name) override;
	bool RunKernel(size_t kernelIndex, size_t totalGridWidth, size_t totalGridHeight, size_t totalGridDepth, size_t blockWidth, size_t blockHeight, size_t blockDepth) override;

	bool AddBuffer(const string& name, size_t size) override;
	bool AddHostBuffer(const string& name, size_t size, void* data) override;
	bool AddAndWriteBuffer(const string& name, void* data, size_t size) override;
	bool WriteBuffer(const string& name, void* data, size_t size) override;
	bool WriteBuffer(size_t bufferIndex, void* data, size_t size) override;
	bool ReadBuffer(const string& name, void* data, size_t size) override;
	bool ReadBuffer(size_t bufferIndex, void* data, size_t size) override;
	int FindBufferIndex(const string& name) override;
	size_t GetBufferSize(const string& name) override;
	size_t GetBufferSize(size_t bufferIndex) override;
	void ClearBuffers() override;
	void* BufferContents(const string& name);

	bool AddAndWriteRgbaImage(const string& name, EmberCLns::eGpuImageAccess access, size_t width, size_t height, void* data, bool shared = false, GLuint texName = 0) override;
	bool WriteImage2D(size_t imageIndex, bool shared, size_t width, size_t height, size_t rowPitch, void* data) override;
	bool ReadImage(const string& name, size_t width, size_t height, size_t rowPitch, bool shared, void* data) override;
	int FindImageIndex(const string& name, bool shared) override;
	bool EnqueueAcquireGLObjects(const string& name) override;
	bool EnqueueReleaseGLObjects(const string& name) override;

	bool SetBufferArg(size_t kernelIndex, uint argIndex, const string& name) override;
	bool SetBufferArg(size_t kernelIndex, uint argIndex, size_t bufferIndex) override;
	bool SetImageArg(size_t kernelIndex, uint argIndex, bool shared, const string& name) override;
	bool SetArgBytes(size_t kernelIndex, uint argIndex, const void* data, size_t size) override;

	bool Ok() const override;
	bool Shared() const override;
	const string& DeviceName() const override;
	size_t LocalMemSize() const override;
	size_t GlobalMemSize() const override;
	size_t MaxAllocSize() const override;
	size_t WarpSize() override;
	EmberCLns::eGpuBackend Backend() const override;

	static bool DeviceAvailable();
	static void Register();

private:
	struct Impl;
	unique_ptr<Impl> m_Impl;
	string m_DeviceName;
};
}
