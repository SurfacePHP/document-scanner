package dev.surfacephp.plugins.documentscanner;

import android.app.*;
import android.content.*;
import android.net.Uri;
import android.os.*;
import dev.surfacephp.app.SurfacePlugin;
import java.io.File;
import java.io.IOException;
import java.util.List;
import java.util.concurrent.CompletableFuture;
import java.util.function.Consumer;
import org.json.*;
import com.google.mlkit.vision.documentscanner.*;
import com.google.mlkit.vision.text.*;
import com.google.mlkit.vision.text.latin.TextRecognizerOptions;
import com.google.mlkit.vision.common.InputImage;

public final class DocumentScanner implements SurfacePlugin {
    static JSONObject result(Object value, String error) {
        try {
            return new JSONObject().put("ok", error == null)
                .put(error == null ? "value" : "error", error != null ? error : value == null ? JSONObject.NULL : value);
        } catch (JSONException impossible) { throw new AssertionError(impossible); }
    }

    private final Handler main = new Handler(Looper.getMainLooper());
    private static int serial;
    private Session active;
    private boolean destroyed;

    @Override public void call(Activity host, String op, JSONObject args, Consumer<JSONObject> done) {
        if (destroyed) { done.accept(result(null, "cancelled")); return; }
        int pages = args.optInt("pages");
        if (!"scan".equals(op) || !(args.opt("pages") instanceof Integer) || pages < 1 || pages > 5
                || !(args.opt("ocr") instanceof Boolean)) {
            done.accept(result(null, "invalid_scan"));
            return;
        }
        if (active != null) { done.accept(result(null, "busy")); return; }
        active = new Session(host, done, pages, args.optBoolean("ocr"));
        active.start();
    }

    @Override public void onActivityResult(int code, int status, Intent data) {
        if (active != null && active.waiting && active.code == code) active.receive(status, data);
    }

    @Override public void onHostDestroyed() {
        destroyed = true;
        if (active != null) active.finish(null, "cancelled");
    }

    private final class Session {
        // A late activity result must not be delivered to a later scan.
        final int code = 0x6d00 | (++serial & 0xff);
        final int limit;
        final boolean ocr;
        final Context context;
        final Runnable timeout = () -> finish(null, "scanner_timeout");
        Activity host;
        Consumer<JSONObject> callback;
        TextRecognizer recognizer;
        boolean waiting;

        Session(Activity host, Consumer<JSONObject> done, int limit, boolean ocr) {
            this.host = host;
            this.callback = done;
            this.limit = limit;
            this.ocr = ocr;
            this.context = host.getApplicationContext();
        }

        void start() {
            main.postDelayed(timeout, 30000);
            try {
                GmsDocumentScannerOptions options = new GmsDocumentScannerOptions.Builder()
                        .setGalleryImportAllowed(true).setPageLimit(limit)
                        .setResultFormats(GmsDocumentScannerOptions.RESULT_FORMAT_JPEG)
                        .setScannerMode(GmsDocumentScannerOptions.SCANNER_MODE_FULL).build();
                GmsDocumentScanning.getClient(options).getStartScanIntent(host).addOnCompleteListener(task -> {
                    if (active != this) return;
                    try {
                        if (host.isDestroyed() || host.isFinishing()) { finish(null, "cancelled"); return; }
                        if (!task.isSuccessful() || task.getResult() == null) throw new IllegalStateException();
                        main.removeCallbacks(timeout);
                        main.postDelayed(timeout, 240000);
                        host.startIntentSenderForResult(task.getResult(), code, null, 0, 0, 0);
                        waiting = true;
                    } catch (Exception failure) { finish(null, "scanner_unavailable"); }
                });
            } catch (RuntimeException | LinkageError failure) { finish(null, "scanner_unavailable"); }
        }

        void receive(int status, Intent data) {
            waiting = false;
            if (status == Activity.RESULT_CANCELED) { finish(null, null); return; }
            try {
                if (status != Activity.RESULT_OK) throw new IllegalStateException();
                GmsDocumentScanningResult scan = GmsDocumentScanningResult.fromActivityResultIntent(data);
                List<GmsDocumentScanningResult.Page> pages = scan == null ? null : scan.getPages();
                if (pages == null || pages.isEmpty() || pages.size() > limit) throw new IllegalStateException();
                if (ocr) recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS);
                read(pages, new JSONArray());
            } catch (RuntimeException | LinkageError failure) { finish(null, "scan_failed"); }
        }

        boolean local(Uri uri) throws IOException {
            if (uri == null || uri.getPath() == null || uri.getPath().isEmpty() || uri.toString().length() > 4096)
                return false;
            String authority = uri.getAuthority();
            if ("content".equals(uri.getScheme())) return authority != null && !authority.isEmpty();
            if (!"file".equals(uri.getScheme()) || (authority != null && !authority.isEmpty())) return false;
            File page = new File(uri.getPath()).getCanonicalFile();
            return page.toPath().startsWith(context.getCacheDir().getCanonicalFile().toPath()) && page.isFile();
        }

        void read(List<GmsDocumentScanningResult.Page> pages, JSONArray rows) {
            try {
                if (rows.length() == pages.size()) { finish(rows, null); return; }
                Uri uri = pages.get(rows.length()).getImageUri();
                if (!local(uri)) throw new IOException();
                JSONObject page = new JSONObject().put("uri", uri.toString()).put("text", "");
                rows.put(page);
                if (!ocr) { read(pages, rows); return; }
                // ContentResolver and JPEG decoding can block the main thread.
                CompletableFuture.supplyAsync(() -> {
                    try { return InputImage.fromFilePath(context, uri); }
                    catch (IOException | RuntimeException failure) { return null; }
                }).whenCompleteAsync((image, failure) -> {
                    if (active != this) return;
                    if (image == null || failure != null) { finish(null, "page_failed"); return; }
                    try {
                        recognizer.process(image).addOnCompleteListener(task -> {
                            if (active != this) return;
                            try {
                                String text = task.getResult().getText();
                                if (text == null || text.length() > 65536) throw new IllegalStateException();
                                page.put("text", text);
                                read(pages, rows);
                            } catch (Exception invalid) { finish(null, "ocr_failed"); }
                        });
                    } catch (RuntimeException invalid) { finish(null, "ocr_failed"); }
                }, context.getMainExecutor());
            } catch (Exception failure) { finish(null, "page_failed"); }
        }

        void finish(Object value, String error) {
            if (active != this) return;
            active = null;
            main.removeCallbacks(timeout);
            if (waiting && !host.isDestroyed()) {
                try { host.finishActivity(code); } catch (RuntimeException ignored) {}
            }
            host = null;
            if (recognizer != null) {
                try { recognizer.close(); } catch (RuntimeException ignored) {}
                recognizer = null;
            }
            Consumer<JSONObject> done = callback;
            callback = null;
            done.accept(result(value, error));
        }
    }
}
