package dev.atdev.redquest;
import android.app.Activity;
import android.os.Bundle;
import android.graphics.Color;
import android.opengl.GLSurfaceView;
import android.view.*;
import android.widget.*;
import android.util.AtomicFile;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;

public final class MainActivity extends Activity {
    private GLSurfaceView screen;private QuestRenderer renderer;private TextView stats,message;private final Button[] slots=new Button[5];
    private AtomicFile file;
    private int move=-1,aim=-1;private float ox,oy,lx,ly;
    private int dp(float n){return (int)(n*getResources().getDisplayMetrics().density+.5f);}
    private String asset(String name)throws IOException{
        try(InputStream in=getAssets().open(name);ByteArrayOutputStream out=new ByteArrayOutputStream()){
            byte[] b=new byte[8192];int n;while((n=in.read(b))!=-1)out.write(b,0,n);return out.toString("UTF-8");
        }
    }
    String readSave(){try{return new String(file.readFully(),StandardCharsets.UTF_8);}catch(IOException e){return "";}}
    void writeSave(String data){FileOutputStream out=null;try{out=file.startWrite();out.write(data.getBytes(StandardCharsets.UTF_8));file.finishWrite(out);}catch(IOException e){if(out!=null)file.failWrite(out);}}
    private TextView label(String t){TextView v=new TextView(this);v.setText(t);v.setTextColor(Color.WHITE);v.setTextSize(13);v.setPadding(dp(5),dp(2),dp(5),dp(2));v.setBackgroundColor(0xB0201720);return v;}
    private Button button(String title,String key){Button b=new Button(this);b.setAllCaps(false);b.setText(title);b.setTextSize(12);b.setMinWidth(0);b.setMinimumWidth(0);b.setPadding(dp(2),0,dp(2),0);b.setOnClickListener(v->renderer.actions.add(key));return b;}
    private void place(FrameLayout root,View v,int w,int h,int gravity,int x,int y){FrameLayout.LayoutParams p=new FrameLayout.LayoutParams(w<0?w:dp(w),h<0?h:dp(h),gravity);if((gravity&Gravity.RIGHT)==Gravity.RIGHT)p.rightMargin=dp(x);else p.leftMargin=dp(x);if((gravity&Gravity.BOTTOM)==Gravity.BOTTOM)p.bottomMargin=dp(y);else p.topMargin=dp(y);root.addView(v,p);}
    @Override public void onCreate(Bundle b){super.onCreate(b);
        getWindow().getDecorView().setSystemUiVisibility(5894|1024|512);getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        file=new AtomicFile(new File(getFilesDir(),"quest.save"));
        try{renderer=new QuestRenderer(this,asset("world.rb")+"\n"+asset("session.rb"));}catch(IOException e){throw new IllegalStateException(e);}
        FrameLayout root=new FrameLayout(this);screen=new GLSurfaceView(this);screen.setEGLContextClientVersion(2);screen.setEGLConfigChooser(8,8,8,0,16,0);screen.setPreserveEGLContextOnPause(true);screen.setRenderer(renderer);
        root.addView(screen,new FrameLayout.LayoutParams(-1,-1));screen.setOnTouchListener((v,event)->touch(event));
        stats=label("RedQuest · Cargando mundo");message=label("");place(root,stats,-2,-2,Gravity.TOP|Gravity.LEFT,8,6);
        place(root,message,-2,-2,Gravity.BOTTOM|Gravity.LEFT,8,52);
        TextView cross=label("+");cross.setBackgroundColor(Color.TRANSPARENT);cross.setTextSize(24);cross.setGravity(Gravity.CENTER);place(root,cross,34,34,Gravity.CENTER,0,0);
        TextView movement=label("↕  MOVER  ↔");movement.setGravity(Gravity.CENTER);movement.setTextColor(0xDFFFFFFF);place(root,movement,112,80,Gravity.BOTTOM|Gravity.LEFT,14,90);
        LinearLayout hotbar=new LinearLayout(this);String[] names={"Arcilla","Roca","Cobre","Cristal","Baliza"};
        for(int i=0;i<5;i++){slots[i]=button(names[i],""+(i+1));final String k=""+(i+1);slots[i].setOnClickListener(v->renderer.actions.add(k));hotbar.addView(slots[i],new LinearLayout.LayoutParams(dp(74),dp(44)));}
        place(root,hotbar,-2,44,Gravity.BOTTOM|Gravity.CENTER_HORIZONTAL,0,4);
        LinearLayout actions=new LinearLayout(this);actions.setOrientation(LinearLayout.VERTICAL);
        for(String[] pair:new String[][]{{"Extraer","x"},{"Poner","e"},{"Fabricar","c"},{"Comer","f"}})actions.addView(button(pair[0],pair[1]),new LinearLayout.LayoutParams(dp(84),dp(43)));
        place(root,actions,84,-2,Gravity.RIGHT|Gravity.CENTER_VERTICAL,10,0);
        Button save=button("Guardar","");save.setOnClickListener(v->screen.queueEvent(()->renderer.checkpoint()));place(root,save,84,44,Gravity.TOP|Gravity.RIGHT,10,5);
        setContentView(root);
    }
    private boolean touch(MotionEvent e){
        int a=e.getActionMasked(),i=e.getActionIndex(),id=e.getPointerId(i);
        if(a==MotionEvent.ACTION_DOWN||a==MotionEvent.ACTION_POINTER_DOWN){
            float x=e.getX(i),y=e.getY(i);if(x<screen.getWidth()*.42f&&move<0){move=id;ox=x;oy=y;}else if(aim<0){aim=id;lx=x;ly=y;}
        }else if(a==MotionEvent.ACTION_MOVE){
            for(int j=0;j<e.getPointerCount();j++){int p=e.getPointerId(j);float x=e.getX(j),y=e.getY(j);
                if(p==move){renderer.strafe=Math.max(-1,Math.min(1,(x-ox)/dp(45)));renderer.forward=Math.max(-1,Math.min(1,(oy-y)/dp(45)));}
                if(p==aim){renderer.look((x-lx)*.006f,(ly-y)*.006f);lx=x;ly=y;}
            }
        }else if(a==MotionEvent.ACTION_UP||a==MotionEvent.ACTION_POINTER_UP){if(id==move){move=-1;renderer.forward=renderer.strafe=0;}if(id==aim)aim=-1;}
        else if(a==MotionEvent.ACTION_CANCEL){move=aim=-1;renderer.forward=renderer.strafe=0;}return true;
    }
    void hud(float[] f,String msg){stats.setText("REDQUEST   Vida "+(int)f[6]+"  |  Hambre "+(int)f[7]+"  |  Balizas "+(int)f[10]+"/3  |  Raciones "+(int)f[9]);message.setText(msg);
        String[] names={"Arcilla","Roca","Cobre","Cristal","Baliza"};for(int i=0;i<5;i++){slots[i].setText(names[i]+" "+(int)f[11+i]);slots[i].setSelected((int)f[8]==i+1);slots[i].setAlpha((int)f[8]==i+1?1f:.72f);}}
    @Override protected void onPause(){super.onPause();renderer.forward=renderer.strafe=0;CountDownLatch done=new CountDownLatch(1);screen.queueEvent(()->{try{renderer.checkpoint();}finally{done.countDown();}});try{done.await(700,TimeUnit.MILLISECONDS);}catch(InterruptedException e){Thread.currentThread().interrupt();}screen.onPause();}
    @Override protected void onResume(){super.onResume();if(screen!=null)screen.onResume();}
}
