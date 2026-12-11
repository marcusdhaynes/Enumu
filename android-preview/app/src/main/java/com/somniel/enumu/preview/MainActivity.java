package com.somniel.enumu.preview;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.Intent;
import android.database.Cursor;
import android.net.Uri;
import android.os.Bundle;
import android.provider.DocumentsContract;
import android.provider.DocumentsContract.Document;
import android.view.View;
import android.widget.*;
import java.util.*;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

public final class MainActivity extends Activity {
    private static final int CHOOSE=7, MAX_CHILDREN=500;
    private final ExecutorService io=Executors.newSingleThreadExecutor();
    private Uri selectedTree;
    private TextView result;
    private EditText prefix;
    private Button choose, preview, apply;
    private List<Change> planned=Collections.emptyList();

    static final class Entry {
        final String id, name;
        final boolean rename;
        Entry(String id,String name,boolean rename){this.id=id;this.name=name;this.rename=rename;}
    }
    static final class Change {
        final Entry from;
        final String to;
        Change(Entry from,String to){this.from=from;this.to=to;}
    }
    static List<Change> plan(List<Entry> current,String prefix){
        if(prefix.trim().isEmpty()||prefix.length()>60||!prefix.matches("[\\p{L}\\p{N} _.-]+")||prefix.startsWith("."))throw new IllegalArgumentException("Enter a prefix using letters, numbers, spaces, underscores, dots or hyphens");
        Set<String> occupied=new HashSet<>(), destinations=new HashSet<>();
        List<Change> output=new ArrayList<>();
        for(Entry e:current)occupied.add(e.name.toLowerCase(Locale.ROOT));
        for(Entry e:current){
            if(!e.rename)continue;
            String to=prefix+e.name, normalized=to.toLowerCase(Locale.ROOT);
            if(to.getBytes(java.nio.charset.StandardCharsets.UTF_8).length>240||
                occupied.contains(normalized)||!destinations.add(normalized))
                throw new IllegalArgumentException("Name collision or filename too long: "+to);
            output.add(new Change(e,to));
        }
        return output;
    }

    @Override protected void onCreate(Bundle saved){
        super.onCreate(saved);
        LinearLayout column=new LinearLayout(this);
        column.setOrientation(LinearLayout.VERTICAL);column.setPadding(32,32,32,32);
        TextView title=new TextView(this);title.setText("Enumu"); title.setTextSize(32); column.addView(title);
        TextView subtitle=new TextView(this);subtitle.setText("Android preview · Add a prefix to files in one chosen folder. Subfolders are not modified."); column.addView(subtitle);
        choose=new Button(this);choose.setText("Choose Folder");column.addView(choose);
        prefix=new EditText(this); prefix.setSingleLine(); prefix.setHint("Filename prefix");column.addView(prefix);
        preview=new Button(this);preview.setText("Preview Renames");preview.setEnabled(false);column.addView(preview);
        apply=new Button(this);apply.setText("Apply Preview");apply.setEnabled(false);column.addView(apply);
        result=new TextView(this);result.setText("Choose one folder to begin."); column.addView(result);
        ScrollView scroll=new ScrollView(this);scroll.addView(column);setContentView(scroll);
        choose.setOnClickListener(v->startActivityForResult(new Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(
          Intent.FLAG_GRANT_READ_URI_PERMISSION|Intent.FLAG_GRANT_WRITE_URI_PERMISSION),CHOOSE));
        prefix.addTextChangedListener(new android.text.TextWatcher(){
            public void beforeTextChanged(CharSequence s,int start,int count,int after){}
            public void onTextChanged(CharSequence s,int start,int before,int count){invalidatePreview();}
            public void afterTextChanged(android.text.Editable s){}
        });
        preview.setOnClickListener(v->{
            Uri tree=selectedTree;String edit=prefix.getText().toString();invalidatePreview();setBusy(true);
            io.execute(()->{
                try{
                    List<Change> entries=plan(children(tree),edit);
                    runOnUiThread(()->{
                        if(isDestroyed())return;
                        planned=entries;setBusy(false);
                        StringBuilder lines=new StringBuilder(entries.isEmpty()?"No writable files in this folder.":entries.size()+" proposed renames");
                        for(Change change:entries)lines.append("\n").append(change.from.name).append(" → ").append(change.to);
                        result.setText(lines.toString());
                    });
                }catch(Exception e){error("Preview failed: "+e.getMessage());}
            });
        });
        apply.setOnClickListener(v->{
            Uri tree=selectedTree;String edit=prefix.getText().toString();
            List<Change> confirmed=new ArrayList<>(planned);
            new AlertDialog.Builder(this).setTitle("Apply "+confirmed.size()+" renames?")
                .setMessage("Only files in the chosen folder will change. If the provider stops a batch, completed renames remain and are listed.")
                .setNegativeButton("Cancel",null).setPositiveButton("Rename Files",(d,w)->apply(tree,edit,confirmed)).show();
        });
    }
    private void invalidatePreview(){planned=Collections.emptyList();apply.setEnabled(false);}
    private void setBusy(boolean busy){
        choose.setEnabled(!busy);prefix.setEnabled(!busy);preview.setEnabled(!busy&&selectedTree!=null);apply.setEnabled(!busy&&!planned.isEmpty());
    }
    private void error(String message){runOnUiThread(()->{if(!isDestroyed()){invalidatePreview();setBusy(false);result.setText(message);}});}
    @Override protected void onActivityResult(int request,int status,Intent data){
        super.onActivityResult(request,status,data);
        if(request!=CHOOSE||status!=RESULT_OK||data==null)return;
        Uri tree=data.getData();
        if(tree==null||!"content".equals(tree.getScheme())||!DocumentsContract.isTreeUri(tree)||
            (data.getFlags()&Intent.FLAG_GRANT_WRITE_URI_PERMISSION)==0){
            error("The selected folder did not grant write access.");return;
        }
        selectedTree=tree;invalidatePreview();setBusy(false);result.setText("Folder selected. Enter a prefix, then preview.");
    }

    private List<Entry> children(Uri tree) throws Exception{
        String root=DocumentsContract.getTreeDocumentId(tree);
        Uri list=DocumentsContract.buildChildDocumentsUriUsingTree(tree,root);
        String[] columns={Document.COLUMN_DOCUMENT_ID,Document.COLUMN_DISPLAY_NAME,Document.COLUMN_MIME_TYPE,Document.COLUMN_FLAGS};
        List<Entry> entries=new ArrayList<>();
        try(Cursor rows=getContentResolver().query(list,columns,null,null,null)){
            if(rows==null)throw new IllegalStateException("Folder provider unavailable");
            while(rows.moveToNext()){
                if(entries.size()>=MAX_CHILDREN)throw new IllegalStateException("Choose a folder with at most "+MAX_CHILDREN+" items");
                boolean supported=!Document.MIME_TYPE_DIR.equals(rows.getString(2))
                    && (rows.getInt(3)&Document.FLAG_SUPPORTS_RENAME)!=0;
                String id=rows.getString(0),name=rows.getString(1);
                if(id==null||name==null)throw new IllegalStateException("Folder provider returned incomplete data");
                entries.add(new Entry(id,name,supported));
            }
        }
        return entries;
    }
    private static Map<String,String> previewMap(List<Change> changes){
        Map<String,String> byId=new HashMap<>();
        for(Change c:changes)if(byId.put(c.from.id,c.from.name+"\u0000"+c.to)!=null)throw new IllegalStateException("Duplicate document");
        return byId;
    }
    private void apply(Uri tree,String edit,List<Change> confirmed){
        invalidatePreview();setBusy(true);
        io.execute(()->{
            StringBuilder changed=new StringBuilder();int done=0;String message;
            try{
                if(!previewMap(confirmed).equals(previewMap(plan(children(tree),edit))))
                    throw new IllegalStateException("Folder changed since preview. Preview again.");
                for(Change c:confirmed){
                    if(Thread.currentThread().isInterrupted())throw new InterruptedException("Activity closed");
                    Uri file=DocumentsContract.buildDocumentUriUsingTree(tree,c.from.id);
                    Uri renamed=DocumentsContract.renameDocument(getContentResolver(),file,c.to);
                    if(renamed==null)throw new IllegalStateException("Provider refused rename: "+c.from.name);
                    done++;changed.append("\n").append(c.from.name).append(" → requested ").append(c.to);
                    try(Cursor row=getContentResolver().query(renamed,new String[]{Document.COLUMN_DISPLAY_NAME},null,null,null)){
                        if(row==null||!row.moveToFirst()||!c.to.equals(row.getString(0)))
                            throw new IllegalStateException("Provider applied a different name; check the folder");
                    }
                }
                message="Renamed "+done+" files."+changed;
            }catch(Exception e){message="Stopped after "+done+" accepted attempts. "+e.getMessage()+changed;}
            String finalMessage=message;runOnUiThread(()->{if(!isDestroyed()){setBusy(false);result.setText(finalMessage);}});
        });
    }
    @Override protected void onDestroy(){io.shutdownNow();super.onDestroy();}
}
