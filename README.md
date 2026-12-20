<p align="center">
  <a href="https://github.com/SurfacePHP/surface"><img src="docs/banner.svg" alt="SurfacePHP Document Scanner" width="100%"></a>
</p>

<p align="center"><strong>Document scanning with optional OCR via Android ML Kit and iOS VisionKit</strong></p>

<p align="center">
  <a href="https://packagist.org/packages/surfacephp/document-scanner"><img alt="Packagist downloads" src="https://img.shields.io/packagist/dt/surfacephp/document-scanner?style=flat-square&amp;logo=packagist"></a>
</p>

<p align="center"><a href="LICENSE">MIT</a> · <a href="https://opencollective.com/surfacephp">Sponsor SurfacePHP</a></p>

Android ML Kit and iOS VisionKit scanning with optional OCR.

Install with `composer require surfacephp/document-scanner`. Rebuild the native app.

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
