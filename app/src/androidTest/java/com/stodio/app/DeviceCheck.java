package com.stodio.app;

import android.app.Activity;
import android.app.Instrumentation;
import android.content.Context;
import android.content.Intent;
import android.graphics.Bitmap;
import android.os.Bundle;
import android.util.Log;
import android.view.View;
import android.view.ViewGroup;
import android.widget.ScrollView;
import android.widget.TextView;

import java.io.File;
import java.io.FileOutputStream;

/**
 * Runs the real app on an emulator (.github/workflows/device-test.yml): opens the first screen, takes pictures, and
 * fails when anything crashes. Not part of the APK. Add the app's own checks in app() with say(), open(), click() and
 * shot(); it is in the app's package, so it can call its classes directly.
 */
public final class DeviceCheck extends Instrumentation {
    private final StringBuilder report = new StringBuilder();
    private int failed;
    private Context app;

    private void app() throws Exception {
        Activity a = open(new Intent(app, MainActivity.class));
        shot("1_main");
        bottom(a);
        shot("1_main_bottom");
        say(!App.crashFile(app).exists(), "no crash report");
        a.finish();
    }

    // ---- the harness ----

    @Override public void onCreate(Bundle b) {
        super.onCreate(b);
        start();
    }

    @Override public void onStart() {
        super.onStart();
        app = getTargetContext();
        try {
            app();
        } catch (Throwable e) {
            say(false, "crash: " + Log.getStackTraceString(e));
        }
        Bundle b = new Bundle();
        b.putString("report", "\n" + report + "\n--- app log ---\n" + App.logText() + "\n"
                + (failed == 0 ? "DEVICE OK" : "DEVICE FAILED " + failed) + "\n");
        finish(failed == 0 ? Activity.RESULT_OK : Activity.RESULT_CANCELED, b);
    }

    private void say(boolean ok, String s) {
        if (!ok) failed++;
        report.append(ok ? "PASS " : "FAIL ").append(s).append('\n');
        Log.i("DeviceCheck", (ok ? "PASS " : "FAIL ") + s);
    }

    private Activity open(Intent i) throws Exception {
        Activity a = startActivitySync(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
        Thread.sleep(2000);
        say(!a.isFinishing(), "open " + a.getClass().getSimpleName());
        return a;
    }

    /** Saves the whole screen; the workflow collects the pictures. */
    private void shot(String name) throws Exception {
        waitForIdleSync();
        Bitmap b = getUiAutomation().takeScreenshot();
        if (b == null) throw new IllegalStateException("no screenshot");
        FileOutputStream o = new FileOutputStream(new File(app.getExternalFilesDir(null), name + ".png"));
        b.compress(Bitmap.CompressFormat.PNG, 100, o);
        o.close();
    }

    /** The visible text or button with exactly this text, or null. */
    private static View find(View v, String text) {
        if (v instanceof TextView && v.isShown() && text.contentEquals(((TextView) v).getText())) return v;
        if (v instanceof ViewGroup) {
            for (int i = 0; i < ((ViewGroup) v).getChildCount(); i++) {
                View f = find(((ViewGroup) v).getChildAt(i), text);
                if (f != null) return f;
            }
        }
        return null;
    }

    private void click(final Activity a, final String text) throws Exception {
        final boolean[] ok = new boolean[1];
        runOnMainSync(new Runnable() {
            @Override public void run() {
                View v = find(a.getWindow().getDecorView(), text);
                ok[0] = v != null;
                if (v != null) v.performClick();            // its answer is false for a radio button, even when it worked
            }
        });
        say(ok[0], "click " + text);
        Thread.sleep(700);
    }

    /** Scrolls to the end, when the screen is a ScrollView. */
    private void bottom(final Activity a) throws Exception {
        runOnMainSync(new Runnable() {
            @Override public void run() {
                View v = ((ViewGroup) a.findViewById(android.R.id.content)).getChildAt(0);
                if (v instanceof ScrollView) ((ScrollView) v).fullScroll(View.FOCUS_DOWN);
            }
        });
        Thread.sleep(700);
    }
}
