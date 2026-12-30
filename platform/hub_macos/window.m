// Native window operations with no callbacks into Blood.
#include <mach/mach.h>
#include <time.h>
#import <Metal/Metal.h>
#import <IOSurface/IOSurface.h>

// The main thread owns one pending snapshot per card. UI command buffers retain
// their own destinations, so even a slow reader never races a subsequent blit.
static id<MTLTexture> pending[4];

// Copy only the viewport of a padded single-plane backing. Completion is the
// last possible read of the producer's surface, before Blood returns its credit.
uint64_t sb_snapshot(uint64_t pane, IOSurfaceRef surface, uint64_t w, uint64_t h) {
    if (pane >= 4 || !surface || IOSurfaceGetPlaneCount(surface) != 0 ||
        IOSurfaceGetBytesPerElement(surface) != 4 || !w || !h || w > 4096 || h > 4096)
        return 0;
    size_t sw = IOSurfaceGetWidth(surface), sh = IOSurfaceGetHeight(surface);
    if (sw < w || sh < h || sw > 8192 || sh > 8192 ||
        IOSurfaceGetBytesPerRow(surface) < sw * 4 ||
        IOSurfaceGetBytesPerRow(surface) > 65536 ||
        IOSurfaceGetAllocSize(surface) < sh * IOSurfaceGetBytesPerRow(surface)) return 0;
    @autoreleasepool {
        static id<MTLCommandQueue> queue;
        if (!queue) queue = [MTLCreateSystemDefaultDevice() newCommandQueue];
        MTLTextureDescriptor *d = [MTLTextureDescriptor
            texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm_sRGB
            width:sw height:sh mipmapped:NO];
        d.storageMode = MTLStorageModeShared;
        d.usage = MTLTextureUsageShaderRead;
        id<MTLTexture> src = [queue.device newTextureWithDescriptor:d iosurface:surface plane:0];
        d.storageMode = MTLStorageModePrivate;
        d.width = w;
        d.height = h;
        id<MTLTexture> dst = [queue.device newTextureWithDescriptor:d];
        if (!src || !dst) return 0;
        id<MTLCommandBuffer> buffer = [queue commandBuffer];
        id<MTLBlitCommandEncoder> copy = [buffer blitCommandEncoder];
        if (!copy) return 0;
        [copy copyFromTexture:src sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0,0,0)
            sourceSize:MTLSizeMake(w,h,1) toTexture:dst destinationSlice:0 destinationLevel:0
            destinationOrigin:MTLOriginMake(0,0,0)];
        [copy endEncoding];
        [buffer commit];
        [buffer waitUntilCompleted];
        if (buffer.status != MTLCommandBufferStatusCompleted) return 0;
        pending[pane] = dst;
        return 1;
    }
}

// Borrow until the window retains it, or drop an obsolete pending snapshot.
uint64_t sb_texture(uint64_t pane, uint64_t clear) {
    if (pane >= 4) return 0;
    if (clear) pending[pane] = nil;
    return (uintptr_t)(__bridge void *)pending[pane];
}

// Only this process; RSS includes mapped surfaces. CPU is summed across threads.
uint64_t sb_usage(uint64_t *rss) {
    mach_task_basic_info_data_t info = {0};
    mach_msg_type_number_t count = MACH_TASK_BASIC_INFO_COUNT;
    if (task_info(mach_task_self(), MACH_TASK_BASIC_INFO, (task_info_t)&info, &count)
        != KERN_SUCCESS) return 0;
    *rss = info.resident_size;
    return clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID);
}
