# DocumentScanner

Android ML Kit document scanning with optional Latin text recognition. Private development package, `composer require surfacephp/document-scanner:dev-main`
after registering this repository as a Composer VCS source. Rebuild the native app.

```php
use Surface\DocumentScanner\DocumentScanner;

DocumentScanner::scan(2);
```

Requires recent Google Play Services and a compatible device. The first scan may download scanner components. Resolves to null on cancellation, otherwise an array of `{uri,text}`. JPEG content URIs are temporary and local to the device. With OCR disabled, text is empty. Do not send confidential documents to preview hosts.

Run `composer test` for the PHP bridge contract. Native behavior requires a device.
