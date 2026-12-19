<?php

declare(strict_types=1);

namespace Surface\DocumentScanner;

use InvalidArgumentException;
use Surface\Native;
use Surface\NativeRequest;

final class DocumentScanner
{
    public static function scan(int $pages = 1, bool $ocr = true): NativeRequest
    {
        if ($pages < 1 || $pages > 5) {
            throw new InvalidArgumentException('Choose one to five pages.');
        }
        return Native::request('document_scanner', 'scan', compact('pages', 'ocr'));
    }
}
