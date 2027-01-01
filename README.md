<p align="center">
  <a href="https://github.com/SurfacePHP/surface"><img src="docs/banner.svg" alt="SurfacePHP Document Scanner" width="100%"></a>
</p>

<p align="center"><strong>Document scanning with optional OCR via Android ML Kit and iOS VisionKit</strong></p>

<p align="center"><a href="LICENSE">MIT</a> · <a href="https://opencollective.com/surfacephp">Sponsor SurfacePHP</a></p>

Android ML Kit and iOS VisionKit scanning with optional OCR.

With the private catalog configured, run `surface plugin add document-scanner`
in the project. Rebuild the native app. In the `places` example use `Scan`
and `OCR` to compare cancellation and page recognition on synthetic pages.

```php
use Surface\DocumentScanner\DocumentScanner;

DocumentScanner::scan(2);
```

Android requires recent Google Play Services and a compatible device. The first scan may download scanner components. Resolves to null on cancellation, otherwise an array of `{uri,text}`. JPEG content URIs or cache file URLs are temporary and local to the device. With OCR disabled, text is empty. Do not send confidential documents to preview hosts.

Pass a page count from 1 to 5. Android checks the returned count against
your requested limit. One scan can run at a time (`busy`). Handle synchronous
validation errors and asynchronous `scanner_unavailable`, `scan_failed`,
`page_failed` and `ocr_failed` errors. The Latin recognizer accepts up to
65,536 UTF-16 code units per page. The launch request has a 30-second limit;
the scanner and OCR have four minutes together (`scanner_timeout`).
Rebuild Android clients when upgrading: closing the host cancels pending
work, and late results cannot complete a subsequent scan.

iOS needs a physical device with VisionKit document camera support. VisionKit lets the
user scan any number of pages; the plugin rejects excess pages after scanning.
It returns protected temporary `file:` URLs. Copy needed files before the OS purges them.
Rebuild the iOS app after upgrading. Start a scan in the foreground. Moving
to the background cancels the scan (null); termination returns `host_closed`.
The four-minute `scanner_timeout` covers capture and OCR. Failed or cancelled
scans discard their temporary files, including unfinished page sets.
With other camera plugins use the SDK's shared privacy description support
and set `SURFACE_APPLE_NSCameraUsageDescription` to explain all camera uses.

Run `composer test` for the PHP bridge contract. Native behavior requires a device.
