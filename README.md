# DocumentScanner

Android ML Kit and iOS VisionKit scanning with optional OCR. Private development package, `composer require surfacephp/document-scanner:dev-main`
after registering this repository as a Composer VCS source. Rebuild the native app.

```php
use Surface\DocumentScanner\DocumentScanner;

DocumentScanner::scan(2);
```

Android requires recent Google Play Services and a compatible device. The first scan may download scanner components. Resolves to null on cancellation, otherwise an array of `{uri,text}`. JPEG content URIs are temporary and local to the device. With OCR disabled, text is empty. Do not send confidential documents to preview hosts.

iOS needs a physical device with VisionKit document camera support. VisionKit lets the
user scan any number of pages; the plugin rejects excess pages after scanning.
It returns protected temporary `file:` URLs. Copy needed files before the OS purges them.
With other camera plugins use the SDK's shared privacy description support
and set `SURFACE_APPLE_NSCameraUsageDescription` to explain all camera uses.

Run `composer test` for the PHP bridge contract. Native behavior requires a device.
