#import "SurfaceApplePlugin.h"
#import <VisionKit/VisionKit.h>
#import <Vision/Vision.h>

@interface SurfaceDocumentSession : NSObject <VNDocumentCameraViewControllerDelegate>
@property(nonatomic, copy) SurfaceCompletion completion;
@property(nonatomic) NSUInteger limit;
@property(nonatomic) BOOL ocr;
@end

static SurfaceDocumentSession *active;

@implementation SurfaceDocumentSession
- (void)finish:(id)result error:(NSString *)error {
    if (active != self) return;
    SurfaceCompletion callback = self.completion;
    self.completion = nil;
    active = nil;
    callback(result, error);
}

- (void)documentCameraViewControllerDidCancel:(VNDocumentCameraViewController *)camera {
    [camera dismissViewControllerAnimated:YES completion:^{ [self finish:NSNull.null error:nil]; }];
}

- (void)documentCameraViewController:(VNDocumentCameraViewController *)camera didFailWithError:(NSError *)error {
    [camera dismissViewControllerAnimated:YES completion:^{ [self finish:nil error:@"scan_failed"]; }];
}

- (void)documentCameraViewController:(VNDocumentCameraViewController *)camera
                   didFinishWithScan:(VNDocumentCameraScan *)scan {
    [camera dismissViewControllerAnimated:YES completion:^{
        if (!scan.pageCount || scan.pageCount > self.limit) {
            [self finish:nil error:@"invalid_page_count"];
            return;
        }
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            NSMutableArray *rows = [NSMutableArray array];
            NSURL *folder = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:NSUUID.UUID.UUIDString];
            NSFileManager *manager = NSFileManager.defaultManager;
            BOOL ok = [manager createDirectoryAtURL:folder withIntermediateDirectories:NO attributes:nil error:NULL];
            for (NSUInteger i = 0; ok && i < scan.pageCount; ++i) {
                @autoreleasepool {
                    UIImage *image = [scan imageOfPageAtIndex:i];
                    NSData *jpeg = UIImageJPEGRepresentation(image, 0.9);
                    NSURL *file = [folder URLByAppendingPathComponent:[NSString stringWithFormat:@"%lu.jpg", (unsigned long)i]];
                    ok = jpeg.length && [jpeg writeToURL:file options:NSDataWritingFileProtectionComplete error:NULL];
                    if (!ok) break;
                    NSMutableString *text = [NSMutableString string];
                    if (self.ocr) {
                        VNRecognizeTextRequest *recognize = [VNRecognizeTextRequest new];
                        recognize.recognitionLevel = VNRequestTextRecognitionLevelAccurate;
                        VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithData:jpeg options:@{}];
                        ok = [handler performRequests:@[recognize] error:NULL];
                        if (!ok) break;
                        for (VNRecognizedTextObservation *line in recognize.results) {
                            VNRecognizedText *best = [line topCandidates:1].firstObject;
                            if (!best) continue;
                            if (text.length) [text appendString:@"\n"];
                            [text appendString:best.string];
                            if (text.length > 65536) { ok = NO; break; }
                        }
                    }
                    [rows addObject:@{@"uri":file.absoluteString, @"text":text}];
                }
            }
            if (!ok) [manager removeItemAtURL:folder error:NULL];
            dispatch_async(dispatch_get_main_queue(), ^{
                [self finish:ok ? rows : nil error:ok ? nil : @"page_failed"];
            });
        });
    }];
}
@end

SURFACE_APPLE_PLUGIN(document_scanner, ^(NSString *op, NSDictionary *args, SurfaceCompletion done) {
    if (![op isEqualToString:@"scan"] || ![args[@"pages"] isKindOfClass:NSNumber.class] ||
        ![args[@"ocr"] isKindOfClass:NSNumber.class] || [args[@"pages"] integerValue] < 1 ||
        [args[@"pages"] integerValue] > 5) { done(nil, @"invalid_scan"); return; }
    if (active) { done(nil, @"busy"); return; }
    UIViewController *host = surface_apple_presenter();
    if (!host.view.window || ![VNDocumentCameraViewController isSupported] ||
        ![NSBundle.mainBundle objectForInfoDictionaryKey:@"NSCameraUsageDescription"]) {
        done(nil, @"scanner_unavailable"); return;
    }
    active = [SurfaceDocumentSession new];
    active.completion = done;
    active.limit = [args[@"pages"] unsignedIntegerValue];
    active.ocr = [args[@"ocr"] boolValue];
    VNDocumentCameraViewController *camera = [VNDocumentCameraViewController new];
    camera.delegate = active;
    camera.modalPresentationStyle = UIModalPresentationFullScreen;
    [host presentViewController:camera animated:YES completion:nil];
})
