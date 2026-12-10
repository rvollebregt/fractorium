# Metal GPU Renderer for macOS

The macOS app renders on the GPU through Metal or OpenCL. Both backends run the same renderer (`RendererCL`) and the same generated kernels. The Qt builds for Windows and Linux use OpenCL only.

## Architecture

```
Source/EmberCL/
  GpuWrapper.h / .cpp        backend interface and backend registry
  OpenCLWrapper.h / .cpp     OpenCL implementation of GpuWrapper
  RendererClDevice           creates its wrapper from the registry
  RendererCL                 renderer logic shared by both backends
Source/EmberMetal/
  MetalKernelTranslator      OpenCL C kernel source to Metal Shading Language
  MetalWrapper.h / .mm       Metal implementation of GpuWrapper
```

- `GpuWrapper` holds every device operation `RendererCL` uses: programs, kernels, buffers, RGBA float images, kernel arguments and device limits.
- `GpuBackends` maps `eGpuBackend::OPENCL` and `eGpuBackend::METAL` to wrapper factories. EmberCL registers OpenCL; EmberKit registers Metal at engine start. EmberCL has no link dependency on Metal.
- `RendererCL(devices, shared, outputTexID, backend)` selects the backend; batching, strips, temporal samples, density filtering and final accumulation are identical for both.
- The kernel creators and the variation sources produce OpenCL C. `MetalWrapper::AddProgram` translates that source to Metal, compiles it with `newLibraryWithSource`, and caches compiled libraries by translated source.
- Kernel arguments keep their OpenCL indices. The translator returns an argument table per entry point that maps each index to a Metal buffer, inline bytes or texture slot.
- Buffers and textures use `MTLStorageModeShared`; reads and writes are memory copies without a device transfer.
- Metal runs in `float` precision. Double precision stays available on the CPU renderer.

## Backend selection

- Settings › Rendering › GPU backend chooses Metal or OpenCL; Metal is the default. Unavailable backends fall back to the available one.
- The setting applies to open previews immediately, and to final renders and the MCP tools in the app.
- `fractorium-mcp` reads the same setting from the app's preferences; `FRACTORIUM_GPU_BACKEND=metal|openCL` overrides it.
- Preview device labels, the final render summary and `get_status` name the backend.

## Kernel translation

| OpenCL construct | Metal |
|---|---|
| `__kernel void Name(...)` | `kernel void Name(...)`; scalars become `constant T& name [[buffer(i)]]`, pointers keep their address space with `[[buffer(i)]]`, images become `texture2d<float, access::read/write> [[texture(j)]]` |
| `get_global_id`, `get_local_id`, `get_group_id`, `get_local_size`, `get_num_groups`, `get_global_size` | Thread-position kernel parameters |
| `__global`, `__constant`, `__local`, `__private` | `device`, `constant`, `threadgroup`, `thread` |
| Pointer parameters without an address space | `thread` |
| `barrier(CLK_LOCAL_MEM_FENCE)` / `CLK_GLOBAL_MEM_FENCE` | `threadgroup_barrier(mem_flags::mem_threadgroup)` / `mem_flags::mem_device` |
| `(real2)(a, b)` vector literals | `real2(a, b)` |
| `read_imagef(image, sampler, coord)` | `image.read(uint2(clamp(coord, …)))` |
| `write_imagef(image, coord, value)` | `image.write(float4(value), uint2(coord))` |
| `sampler_t` declarations, `#pragma OPENCL` | Removed |
| `double` | `float` |
| `mul_hi`, `mad`, `M_PI` family, `M_SQRT2` family | Preamble macros |
| `sincos(x, &c)`, `modf(x, &i)` | Pointer-form overloads in the preamble |
| `erf`, `lgamma`, `log1p` | Implementations in the preamble |

## Verification

| Check | Result |
|---|---|
| Every regular, pre and post variation kernel and every filter kernel builds on Metal and on OpenCL | 423 variation kernels and 18 filter kernels, both backends (`FRACTORIUM_FULL_KERNEL_CHECK=1`; every 15th variation by default) |
| Compute pipelines allow the 256-thread iteration block | 1024 threads per threadgroup for every kernel |
| Metal render versus OpenCL render, example flames 0, 4 and 9 | Mean absolute difference 1.2–2.5 of 255, within OpenCL run-to-run noise of 1.1–2.2 |
| 8K, supersample 3 on Metal | 4320 of 4320 rows rendered |

| 1920 × 1080, quality 2000, supersample 2 | OpenCL | Metal |
|---|---|---|
| Example flame 0 | 1.22 s | 1.00 s |
| Example flame 4 | 4.05 s | 1.59 s |
| Example flame 9 | 0.44 s | 0.42 s |

## Remaining work

### Parity

- Per-variation point output, CPU versus Metal, threshold `1e-3`, for every variation without random calls (port of `TestCpuGpuResults`).
- Image comparison for all bundled examples and the Japandi set, OpenCL versus Metal.
- Layout checks for every `*CL` struct, compiled on the host and in Metal.
- Ink mode, transparency, early clip and curves rendered on Metal against OpenCL.

### Performance

- Accumulator and histogram reads directly from the shared buffers.
- Interactive preview written to an `MTLTexture` shown by the canvas without a CPU copy.
- Compiled pipelines persisted in an `MTLBinaryArchive`.

### OpenCL retirement on macOS

- Remove the OpenCL backend and the setting from the macOS app once Metal has shipped one release without regressions.

## Risks

| Risk | Mitigation |
|---|---|
| A translator rule misses a construct in a future variation | Full kernel check across all variations on both backends |
| Silent numeric differences in variations | Per-variation CPU versus Metal point test |
| Non-deterministic accumulation order | Images compared statistically, not bitwise |
| Struct layout mismatch between host and Metal | Layout checks for every `*CL` struct |
