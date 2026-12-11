package com.somniel.enumu.preview;
import androidx.test.core.app.ActivityScenario;
import androidx.test.ext.junit.runners.AndroidJUnit4;
import org.junit.Test;
import org.junit.runner.RunWith;
import java.util.List;
import static org.junit.Assert.*;
@RunWith(AndroidJUnit4.class)
public class OfflineAppTest {
 @Test public void launchAndPlanWithoutMutatingRealUserFiles() throws Exception {
  try(ActivityScenario<MainActivity> scenario=ActivityScenario.launch(MainActivity.class)){
   scenario.onActivity(a->{
    List<MainActivity.Change> changes=MainActivity.plan(List.of(
      new MainActivity.Entry("1","a.jpg",true),new MainActivity.Entry("2","subfolder",false)),"Copy ");
    assertEquals(1,changes.size());assertEquals("Copy a.jpg",changes.get(0).to);
    try{MainActivity.plan(List.of(new MainActivity.Entry("1","a.jpg",true),
         new MainActivity.Entry("2","copy A.jpg",false)),"Copy ");fail("collision not rejected");}
    catch(IllegalArgumentException expected){assertTrue(expected.getMessage().contains("collision"));}
   });
  }
 }
}
