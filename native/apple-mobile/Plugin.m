#import "SurfaceApplePlugin.h"
#import <VisionKit/VisionKit.h>
#import <Vision/Vision.h>
#define SurfacePendingOperation SurfaceDocumentOperation
#include "../apple-operation.h"

@interface SurfaceDocumentSession : NSObject <VNDocumentCameraViewControllerDelegate>
@property(nonatomic, strong) SurfaceDocumentOperation *operation;
@property(nonatomic, weak) VNDocumentCameraViewController *camera;
@property(nonatomic) NSUInteger limit;
@property(nonatomic) BOOL ocr;
@end

static SurfaceDocumentSession *active;

@implementation SurfaceDocumentSession
- (void)close {
    [NSNotificationCenter.defaultCenter removeObserver:self];
    VNDocumentCameraViewController *camera = self.camera;
    self.camera = nil;
    camera.delegate = nil;
    if (active == self) active = nil;
    @try {
        if (camera.presentingViewController && !camera.isBeingDismissed)
            [camera dismissViewControllerAnimated:NO completion:nil];
    } @catch (NSException *exception) {}
}

- (void)background:(NSNotification *)note {
    [self.operation resolve:NSNull.null error:nil];
}

- (void)dismiss:(VNDocumentCameraViewController *)camera then:(void (^)(void))block {
    if (!camera || self.camera != camera || active != self) return;
    self.camera = nil;
    camera.delegate = nil;
    __block BOOL delivered = NO;
    @try {
        [camera dismissViewControllerAnimated:YES completion:^{
            if (delivered || self.operation.closed) return;
            delivered = YES;
            block();
        }];
    } @catch (NSException *exception) {
        [self.operation resolve:nil error:@"scan_failed"];
    }
}

- (void)documentCameraViewControllerDidCancel:(VNDocumentCameraViewController *)camera {
    [self dismiss:camera then:^{ [self.operation resolve:NSNull.null error:nil]; }];
}

- (void)documentCameraViewController:(VNDocumentCameraViewController *)camera didFailWithError:(NSError *)error {
    [self dismiss:camera then:^{ [self.operation resolve:nil error:@"scan_failed"]; }];
}

- (NSArray *)writeScan:(VNDocumentCameraScan *)scan count:(NSUInteger)count into:(NSURL *)folder {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSUInteger i = 0; i < count; ++i) @autoreleasepool {
        if (self.operation.closed) return nil;
        UIImage *image = [scan imageOfPageAtIndex:i];
        NSData *jpeg = image ? UIImageJPEGRepresentation(image, 0.9) : nil;
        NSURL *file = [folder URLByAppendingPathComponent:[NSString stringWithFormat:@"%lu.jpg", (unsigned long)i]];
        if (!jpeg.length || ![jpeg writeToURL:file options:NSDataWritingFileProtectionComplete error:NULL]) return nil;
        NSMutableString *text = [NSMutableString string];
        if (self.ocr) {
            VNRecognizeTextRequest *recognize = [VNRecognizeTextRequest new];
            recognize.recognitionLevel = VNRequestTextRecognitionLevelAccurate;
            VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithData:jpeg options:@{}];
            if (![handler performRequests:@[recognize] error:NULL]) return nil;
            for (VNRecognizedTextObservation *line in recognize.results) {
                VNRecognizedText *best = [line topCandidates:1].firstObject;
                if (!best) continue;
                if (text.length) [text appendString:@"\n"];
                if (text.length > 65536 || best.string.length > 65536 - text.length) return nil;
                [text appendString:best.string];
            }
        }
        [rows addObject:@{@"uri":file.absoluteString, @"text":[text copy]}];
    }
    return [rows copy];
}

- (void)documentCameraViewController:(VNDocumentCameraViewController *)camera
                   didFinishWithScan:(VNDocumentCameraScan *)scan {
    [self dismiss:camera then:^{
        NSUInteger count = scan.pageCount;
        if (!count || count > self.limit) {
            [self.operation resolve:nil error:@"invalid_page_count"];
            return;
        }
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            if (self.operation.closed) return;
            NSFileManager *manager = NSFileManager.defaultManager;
            NSURL *folder = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:NSUUID.UUID.UUIDString];
            BOOL created = [manager createDirectoryAtURL:folder withIntermediateDirectories:NO attributes:nil error:NULL];
            NSArray *rows = nil;
            @try { if (created) rows = [self writeScan:scan count:count into:folder]; }
            @catch (NSException *exception) { rows = nil; }
            if (created && !rows) [manager removeItemAtURL:folder error:NULL];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (rows && self.operation.closed) {
                    // Cancellation won the race after the last JPEG was written.
                    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
                        [manager removeItemAtURL:folder error:NULL];
                    });
                    return;
                }
                [self.operation resolve:rows error:rows ? nil : @"page_failed"];
            });
        });
    }];
}
@end

SURFACE_APPLE_PLUGIN(document_scanner, ^(NSString *op, NSDictionary *args, SurfaceCompletion done) {
    NSNumber *pages = args[@"pages"];
    if (![op isEqualToString:@"scan"] || ![pages isKindOfClass:NSNumber.class] || surfaceBoolean(pages) ||
        !surfaceBoolean(args[@"ocr"]) || pages.integerValue < 1 || pages.integerValue > 5 ||
        pages.doubleValue != pages.integerValue) { done(nil, @"invalid_scan"); return; }
    if (active) { done(nil, @"busy"); return; }
    UIViewController *host = surface_apple_presenter();
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive ||
        !host.view.window || ![VNDocumentCameraViewController isSupported] ||
        !surfaceText([NSBundle.mainBundle objectForInfoDictionaryKey:@"NSCameraUsageDescription"], 4096)) {
        done(nil, @"scanner_unavailable"); return;
    }
    SurfaceDocumentSession *session = active = [SurfaceDocumentSession new];
    session.limit = pages.unsignedIntegerValue;
    session.ocr = [args[@"ocr"] boolValue];
    __weak SurfaceDocumentSession *owner = session;
    session.operation = [SurfaceDocumentOperation begin:^(id value, NSString *error) {
        [owner close];
        done(value, error);
    } seconds:240 timeout:@"scanner_timeout"];
    [NSNotificationCenter.defaultCenter addObserver:session selector:@selector(background:)
        name:UIApplicationDidEnterBackgroundNotification object:nil];
    @try {
        VNDocumentCameraViewController *camera = [VNDocumentCameraViewController new];
        session.camera = camera;
        camera.delegate = session;
        camera.modalPresentationStyle = UIModalPresentationFullScreen;
        [host presentViewController:camera animated:YES completion:nil];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (owner && owner.camera == camera && (!camera ||
                (!camera.presentingViewController && host.presentedViewController != camera)))
                [owner.operation resolve:nil error:@"scanner_unavailable"];
        });
    } @catch (NSException *exception) {
        [session.operation resolve:nil error:@"scanner_unavailable"];
    }
})
