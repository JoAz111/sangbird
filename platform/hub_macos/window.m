// Native window operations with no callbacks into Blood.
#include <mach/mach.h>
#include <time.h>
#import <Metal/Metal.h>
#import <IOSurface/IOSurface.h>
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include <fcntl.h>
#include <unistd.h>
#include <dirent.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <removefile.h>
#include <signal.h>

// A marker binds both directories to their identities. Never infer ownership
// from a basename alone, or collect unmarked legacy Blood temporary trees.
struct SBLease {
    uint64_t version, directory, data, device;
    int32_t owner, hub;
};
static const uint64_t version = 0x53424855424c0001ULL;
static const char marker[] = ".sangbird-lease";
static const int directoryFlags = O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC;

// Reject foreign owners and any directory writable by other users.
static bool privateDirectory(int fd, struct stat *st) {
    return fstat(fd,st)==0 && S_ISDIR(st->st_mode) && st->st_uid==geteuid() &&
        !(st->st_mode & 0077);
}

// PID reuse or a permission error defers collection. Signal zero only tests existence.
static bool gone(pid_t pid) {
    return pid > 1 && kill(pid, 0) == -1 && errno == ESRCH;
}

// Never walk paths outside the locked directory. A missing, substituted or
// linked marker, or a changed profile inode, leaves the candidate untouched.
static void collect(int parent, const char *name) {
    int dir = openat(parent, name, directoryFlags);
    if (dir < 0) return;
    int fd = openat(dir, marker, O_RDONLY|O_NONBLOCK|O_CLOEXEC|O_NOFOLLOW|O_EXLOCK);
    struct stat st, key, data;
    struct SBLease lease;
    if (fd >= 0 && privateDirectory(dir,&st) && !fstat(fd,&key) && S_ISREG(key.st_mode) &&
        key.st_uid == geteuid() && key.st_nlink == 1 && (key.st_mode & 0777) == 0600 &&
        key.st_size == sizeof lease && read(fd,&lease,sizeof lease) == sizeof lease &&
        lease.version == version && lease.directory == st.st_ino &&
        lease.device == (uint64_t)st.st_dev && gone(lease.owner) && gone(lease.hub) &&
        !fstatat(dir,"data",&data,AT_SYMLINK_NOFOLLOW) && S_ISDIR(data.st_mode) &&
        data.st_uid == geteuid() && data.st_dev == st.st_dev && data.st_ino == lease.data &&
        !removefileat(dir,"data",NULL,REMOVEFILE_RECURSIVE)) {
        unlinkat(dir,marker,0);
        struct stat check;
        if (!fstatat(parent,name,&check,AT_SYMLINK_NOFOLLOW) &&
            check.st_dev == st.st_dev && check.st_ino == st.st_ino)
            unlinkat(parent,name,AT_REMOVEDIR);
    }
    if (fd >= 0) close(fd);
    close(dir);
}

// Scope enumeration to the dedicated private root, with bounded startup work.
int32_t sb_profiles(const char *path) {
    if (mkdir(path,0700) && errno != EEXIST) return -1;
    int root = open(path,directoryFlags);
    struct stat st;
    if (root < 0) return -1;
    DIR *items = privateDirectory(root,&st) ? fdopendir(root) : NULL;
    if (!items) { close(root); return -1; }
    const char prefix[] = ".window.blood-tmp-";
    for (unsigned i=0; i<512; i++) {
        struct dirent *item = readdir(items);
        if (!item) break;
        if (!strncmp(item->d_name,prefix,sizeof prefix-1)) collect(root,item->d_name);
    }
    closedir(items);
    return 0;
}

// Create data before spawn; publish the lease only after the Hub authenticates.
int32_t sb_lease(const char *path, int32_t hub) {
    int dir = open(path,directoryFlags);
    if (dir < 0) return -1;
    struct stat st, data;
    int result = -1;
    if (!hub) {
        if (!fchmod(dir,0700) && !mkdirat(dir,"data",0700)) result = 0;
    } else if (privateDirectory(dir,&st) &&
               !fstatat(dir,"data",&data,AT_SYMLINK_NOFOLLOW) && S_ISDIR(data.st_mode)) {
        int fd = openat(dir,marker,O_CREAT|O_EXCL|O_WRONLY|O_EXLOCK|O_CLOEXEC,0600);
        if (fd >= 0) {
            struct SBLease lease = {version,st.st_ino,data.st_ino,st.st_dev,getpid(),hub};
            if (write(fd,&lease,sizeof lease) == sizeof lease) result = fd;
            else close(fd);
        }
    }
    close(dir);
    return result;
}

// Release only after the child has been reaped.
void sb_unlease(int32_t fd) { if (fd >= 0) close(fd); }

// One window per executable. A suspended dispatch source leaves all Mach
// messages and rights untouched for Blood. At most one byte awaits a reader.
static dispatch_source_t inbox;
static dispatch_queue_t events;
static int wakePipe[2] = {-1,-1};
static bool signalled;
static dispatch_semaphore_t done;

// The display link runs only while the foreground window has fresh frames.
// A tick wakes the ordinary AppKit pump; it never touches Hub state.
API_AVAILABLE(macos(14.0))
@interface SBRefresh : NSObject
@property(nonatomic,strong) CADisplayLink *link;
@property(nonatomic) uint64_t stamp, interval;
@property(nonatomic) unsigned remaining;
@end

@implementation SBRefresh
// Use the actual display-link interval, including adaptive refresh changes.
- (void)tick:(CADisplayLink *)link {
    self.stamp = clock_gettime_nsec_np(CLOCK_MONOTONIC);
    self.interval = (uint64_t)((link.targetTimestamp-link.timestamp)*1e9);
    if (self.remaining && --_remaining == 0) link.paused = YES;
    NSEvent *wake = [NSEvent otherEventWithType:NSEventTypeApplicationDefined
        location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:0 context:nil
        subtype:0 data1:0 data2:0];
    if (wake) [NSApp postEvent:wake atStart:NO];
}
@end

// The main-thread caller consumes at most one timestamp per turn.
void sb_display(uint64_t action, uint64_t *out) {
    if (@available(macOS 14.0, *)) {
        static SBRefresh *target;
        static NSScreen *screen;
        NSScreen *next = NSApp.mainWindow.screen ?: NSApp.keyWindow.screen;
        if (action == 2 || next != screen) {
            [target.link invalidate];
            target = nil;
            screen = nil;
        }
        if (!next || action == 2) return;
        if (!target) {
            screen = next;
            target = [SBRefresh new];
            target.link = [screen displayLinkWithTarget:target selector:@selector(tick:)];
            target.link.paused = YES;
            float hz = screen.maximumFramesPerSecond;
            target.link.preferredFrameRateRange = CAFrameRateRangeMake(MIN(30,hz),hz,hz);
            [target.link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
        }
        if (action == 1) {
            target.remaining = 4;
            target.link.paused = NO;
        }
        out[0] = [screen.deviceDescription[@"NSScreenNumber"] unsignedLongLongValue];
        out[1] = screen.maximumFramesPerSecond;
        out[2] = target.stamp;
        out[3] = target.interval;
        target.stamp = 0;
    }
}

// Register before initialization so an early reply cannot be missed.
int32_t sb_watch(mach_port_t port) {
    if (inbox || !port || pipe(wakePipe)) return -1;
    for (int i=0; i<2; ++i) {
        if (fcntl(wakePipe[i], F_SETFD, FD_CLOEXEC) ||
            fcntl(wakePipe[i], F_SETFL, O_NONBLOCK)) goto fail;
    }
    events = dispatch_queue_create("org.sangbird.inbox", DISPATCH_QUEUE_SERIAL);
    inbox = dispatch_source_create(DISPATCH_SOURCE_TYPE_MACH_RECV, port, 0, events);
    if (!inbox) goto fail;
    done = dispatch_semaphore_create(0);
    dispatch_source_set_cancel_handler(inbox, ^{ dispatch_semaphore_signal(done); });
    dispatch_source_set_event_handler(inbox, ^{
        if (signalled || dispatch_source_testcancel(inbox)) return;
        dispatch_suspend(inbox);
        signalled = true;
        (void)write(wakePipe[1], "!", 1);
    });
    dispatch_resume(inbox);
    return wakePipe[0];
fail:
    close(wakePipe[0]);
    close(wakePipe[1]);
    return -1;
}

// Re-arm after the bounded drain: a still-readable port triggers another turn.
// Wait for source cancellation before the caller destroys the receive right.
void sb_rearm(uint64_t stop) {
    if (!inbox) return;
    dispatch_sync(events, ^{
        if (stop) dispatch_source_cancel(inbox);
        if (signalled) {
            char byte;
            (void)read(wakePipe[0], &byte, 1);
            signalled = false;
            dispatch_resume(inbox);
        }
    });
    if (stop) {
        if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC))) return;
        close(wakePipe[0]);
        close(wakePipe[1]);
        inbox = nil;
        events = nil;
        done = nil;
    }
}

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
