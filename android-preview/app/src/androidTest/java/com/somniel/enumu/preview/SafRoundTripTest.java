package com.somniel.enumu.preview;

import android.app.Instrumentation;
import android.content.Intent;
import android.provider.DocumentsContract;
import androidx.test.core.app.ActivityScenario;
import androidx.test.ext.junit.runners.AndroidJUnit4;
import androidx.test.platform.app.InstrumentationRegistry;
import androidx.test.uiautomator.*;
import org.junit.Test;
import org.junit.runner.RunWith;
import java.util.regex.Pattern;
import static org.junit.Assert.*;

@RunWith(AndroidJUnit4.class)
public class SafRoundTripTest {
 @Test public void realDocumentProviderRenameInDisposableFolder() throws Exception {
  Instrumentation instrumentation=InstrumentationRegistry.getInstrumentation();
  UiDevice device=UiDevice.getInstance(instrumentation);
  try(ActivityScenario<MainActivity> scenario=ActivityScenario.launch(MainActivity.class)){
   scenario.onActivity(activity->{
    Intent intent=new Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
      .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION|Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
      .putExtra(DocumentsContract.EXTRA_INITIAL_URI,DocumentsContract.buildDocumentUri(
        "com.android.externalstorage.documents","primary:Download/EnumuFixture"));
    activity.startActivityForResult(intent,7);
   });
   UiObject2 use=await(device,Pattern.compile("use this folder",Pattern.CASE_INSENSITIVE));
   use.click();
   await(device,Pattern.compile("allow",Pattern.CASE_INSENSITIVE)).click();
   await(device,Pattern.compile("Folder selected\\..*"));
   UiObject2 prefix=device.wait(Until.findObject(By.clazz("android.widget.EditText")),10000);
   assertNotNull(prefix);
   prefix.setText("Batch ");
   await(device,Pattern.compile("Preview Renames",Pattern.CASE_INSENSITIVE)).click();
   await(device,Pattern.compile("(?s)^1 proposed renames\\s+axo-fixture\\.txt → Batch axo-fixture\\.txt$"));
   await(device,Pattern.compile("Apply Preview",Pattern.CASE_INSENSITIVE)).click();
   await(device,Pattern.compile("Rename Files",Pattern.CASE_INSENSITIVE)).click();
   await(device,Pattern.compile("(?s)^Renamed 1 files.*Batch axo-fixture\\.txt$"));
  }
 }
 private static UiObject2 await(UiDevice device,Pattern text) {
  UiObject2 v=device.wait(Until.findObject(By.text(text)),15000);
  assertNotNull("Missing UI element: "+text, v);
  return v;
 }
}
