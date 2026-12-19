package dev.surfacephp.plugins.documentscanner;

import android.app.*;
import android.content.*;
import android.net.Uri;
import android.os.*;
import dev.surfacephp.app.SurfacePlugin;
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

    private static final int SCAN = 0x6d42;
    private Consumer<JSONObject> callback;
    private TextRecognizer recognizer;
    private Context context;
    private boolean ocr;

    public void call(Activity host, String op, JSONObject args, Consumer<JSONObject> done) {
        int pages = args.optInt("pages");
        if (!"scan".equals(op) || pages<1 || pages>5) { done.accept(result(null,"invalid_scan")); return; }
        if (callback != null) { done.accept(result(null,"busy")); return; }
        callback = done;
        ocr = args.optBoolean("ocr");
        context = host.getApplicationContext();
        try {
            GmsDocumentScannerOptions options = new GmsDocumentScannerOptions.Builder()
                .setGalleryImportAllowed(true).setPageLimit(pages)
                .setResultFormats(GmsDocumentScannerOptions.RESULT_FORMAT_JPEG)
                .setScannerMode(GmsDocumentScannerOptions.SCANNER_MODE_FULL).build();
            GmsDocumentScanning.getClient(options).getStartScanIntent(host).addOnCompleteListener(task -> {
                try {
                    host.startIntentSenderForResult(task.getResult(),SCAN,null,0,0,0);
                } catch (Exception failure) { finish(null,"scanner_unavailable"); }
            });
        } catch (Exception failure) { finish(null,"scanner_unavailable"); }
    }

    @Override public void onActivityResult(int code, int status, Intent data) {
        if (code != SCAN || callback == null) return;
        if (status == Activity.RESULT_CANCELED) { finish(null,null); return; }
        try {
            if (status != Activity.RESULT_OK) throw new IllegalStateException();
            GmsDocumentScanningResult scan = GmsDocumentScanningResult.fromActivityResultIntent(data);
            if (scan == null || scan.getPages() == null || scan.getPages().size()>5) throw new IllegalStateException();
            if (ocr) recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS);
            read(scan.getPages(), new JSONArray());
        } catch (Exception failure) { finish(null,"scan_failed"); }
    }

    private void read(java.util.List<GmsDocumentScanningResult.Page> pages, JSONArray rows) {
        try {
            if (rows.length() == pages.size()) { finish(rows,null); return; }
            Uri uri = pages.get(rows.length()).getImageUri();
            JSONObject page = new JSONObject().put("uri",uri.toString()).put("text","");
            rows.put(page);
            if (!ocr) { read(pages,rows); return; }
            recognizer.process(InputImage.fromFilePath(context,uri)).addOnCompleteListener(task -> {
                try {
                    String text = task.getResult().getText();
                    if (text.length()>65536) throw new IllegalStateException();
                    page.put("text",text);
                    read(pages,rows);
                } catch (Exception failure) { finish(null,"ocr_failed"); }
            });
        } catch (Exception failure) { finish(null,"page_failed"); }
    }

    private void finish(Object value, String error) {
        Consumer<JSONObject> done = callback;
        callback = null;
        if (recognizer != null) recognizer.close();
        recognizer = null;
        if (done != null) done.accept(result(value,error));
    }
}
