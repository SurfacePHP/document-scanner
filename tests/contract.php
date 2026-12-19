<?php

declare(strict_types=1);

use Surface\DocumentScanner\DocumentScanner;

require ($argv[1] ?? dirname(__DIR__) . '/vendor/autoload.php');
require_once dirname(__DIR__) . '/src/DocumentScanner.php';

function surface_native_call(string $plugin, string $op, string $payload): string
{
    if ($plugin !== 'document_scanner' || $op === 'poll') {
        throw new LogicException('Unexpected route');
    }
    json_decode($payload, true, flags: JSON_THROW_ON_ERROR);
    return '{"ok":true,"value":null}';
}

DocumentScanner::scan(2);
try {
    DocumentScanner::scan(6);
    throw new LogicException('Invalid input accepted');
} catch (InvalidArgumentException) {
}

echo "DocumentScanner contract passed\n";
