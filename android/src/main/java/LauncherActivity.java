package dev.jimlewis.trackmeat;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.ActivityNotFoundException;
import android.content.ComponentName;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.os.Bundle;

import java.util.HexFormat;

/** The old preview owns its private workbooks. Launch it without copying any data. */
public final class LauncherActivity extends Activity {
    private static final String PREVIEW = "dev.jimlewis.trackmeat";
    private static final String CHOOSE = "dev.jimlewis.trackmeat.stable.CHOOSE";
    // Published Track Meat previews 10, 11 and 12, respectively.
    private static final String[] PREVIEW_CERTS = {
        "43287ad32e15852d79c725f07bf8c2dd73b77bdffc14642fabbebf05504aac60",
        "d423c799ef3bc459ec063b1314ac07ff1befe6365353daa8038443ee2c143f90",
        "5d07a842cbe970463615723d25f181b978b01b51249607078aeefb48a562da2e"
    };

    private boolean hasPreview() {
        for (String cert : PREVIEW_CERTS) {
            if (getPackageManager().hasSigningCertificate(PREVIEW, HexFormat.of().parseHex(cert),
                    PackageManager.CERT_INPUT_SHA256)) return true;
        }
        return false;
    }

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        SharedPreferences prefs = getSharedPreferences("launcher", MODE_PRIVATE);
        boolean installed = hasPreview();
        if (installed && CHOOSE.equals(getIntent().getAction())) {
            new AlertDialog.Builder(this)
                .setTitle("Which Track Meat should this icon open?")
                .setMessage("The preview keeps its workbooks and pairing. The new app has separate " +
                    "storage. To use it, open a saved ODS or pair with your desktop again.")
                .setPositiveButton("New app", (dialog, which) -> launch(false))
                .setNegativeButton("Existing preview", (dialog, which) -> launch(true))
                .setOnCancelListener(dialog -> finish())
                .show();
            return;
        }
        launch(installed && prefs.getBoolean("preview", true));
    }

    private void launch(boolean preview) {
        SharedPreferences prefs = getSharedPreferences("launcher", MODE_PRIVATE);
        // Persist a changed choice before starting another activity.
        if (preview != prefs.getBoolean("preview", true)) {
            prefs.edit().putBoolean("preview", preview).commit();
        }
        if (preview) {
            // Use the same task as the original launcher. Never forward caller data or grants.
            Intent intent = Intent.makeMainActivity(new ComponentName(PREVIEW, PREVIEW + ".MainActivity"));
            // Give the preview its own task. Otherwise Android can retain it as the
            // root of the new icon's task even after switching to the new app.
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED);
            try {
                startActivity(intent);
            } catch (ActivityNotFoundException | SecurityException unavailable) {
                preview = false;
                prefs.edit().putBoolean("preview", false).commit();
            }
        }
        if (!preview) startActivity(new Intent(this, MainActivity.class));
        finish();
    }
}
