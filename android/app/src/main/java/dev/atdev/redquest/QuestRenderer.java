package dev.atdev.redquest;
import android.opengl.GLSurfaceView;
import android.opengl.Matrix;
import static android.opengl.GLES20.*;
import javax.microedition.khronos.egl.EGLConfig;
import javax.microedition.khronos.opengles.GL10;
import java.nio.*;
import java.util.Arrays;
import java.util.concurrent.ConcurrentLinkedQueue;

final class QuestRenderer implements GLSurfaceView.Renderer {
    final MainActivity host;
    final String source;
    final ConcurrentLinkedQueue<String> actions=new ConcurrentLinkedQueue<>();
    volatile float forward,strafe;
    private float dx,dy;
    private final int[] buffers=new int[17], counts=new int[17];
    private final boolean[] pending=new boolean[16];
    private final float[] projection=new float[16],view=new float[16],matrix=new float[16];
    private int program,position,color,mvp,eye,night;
    private long last, hudTime, saved;
    private boolean started;
    volatile OnlineLink online;
    private String networkStatus="";
    QuestRenderer(MainActivity h,String s){host=h;source=s;}
    synchronized void look(float x,float y){dx+=x;dy+=y;}
    private int shader(int type,String s){
        int sh=glCreateShader(type);glShaderSource(sh,s);glCompileShader(sh);
        int[] ok=new int[1];glGetShaderiv(sh,GL_COMPILE_STATUS,ok,0);
        if(ok[0]==0)throw new IllegalStateException(glGetShaderInfoLog(sh));return sh;
    }
    @Override public void onSurfaceCreated(GL10 ignored,EGLConfig config){
        if(!started){QuestNative.init(source,host.readSave());started=true;}
        int vs=shader(GL_VERTEX_SHADER,"attribute vec3 p;attribute vec3 c;uniform mat4 m;uniform vec3 eye;varying vec3 col;varying float dist;void main(){gl_Position=m*vec4(p,1.);col=c;dist=length(p-eye);}");
        int fs=shader(GL_FRAGMENT_SHADER,"precision mediump float;varying vec3 col;varying float dist;uniform float n;void main(){vec3 sky=mix(vec3(.77,.68,.55),vec3(.12,.14,.23),n);gl_FragColor=vec4(mix(col*(1.-n*.47),sky,smoothstep(19.,52.,dist)),1.);}");
        program=glCreateProgram();glAttachShader(program,vs);glAttachShader(program,fs);glLinkProgram(program);
        int[] ok=new int[1];glGetProgramiv(program,GL_LINK_STATUS,ok,0);if(ok[0]==0)throw new IllegalStateException(glGetProgramInfoLog(program));
        glDeleteShader(vs);glDeleteShader(fs);
        position=glGetAttribLocation(program,"p");color=glGetAttribLocation(program,"c");
        mvp=glGetUniformLocation(program,"m");eye=glGetUniformLocation(program,"eye");night=glGetUniformLocation(program,"n");
        glGenBuffers(17,buffers,0);Arrays.fill(counts,0);Arrays.fill(pending,true);
        glEnable(GL_DEPTH_TEST);glEnable(GL_CULL_FACE);last=0;
    }
    @Override public void onSurfaceChanged(GL10 ignored,int w,int h){
        glViewport(0,0,w,h);Matrix.perspectiveM(projection,0,70f,(float)w/Math.max(1,h),.06f,72f);
    }
    private void upload(int i,float[] data,int usage){
        FloatBuffer b=ByteBuffer.allocateDirect(data.length*4).order(ByteOrder.nativeOrder()).asFloatBuffer();b.put(data).position(0);
        glBindBuffer(GL_ARRAY_BUFFER,buffers[i]);glBufferData(GL_ARRAY_BUFFER,data.length*4,b,usage);counts[i]=data.length/6;
    }
    private void draw(int i){
        if(counts[i]==0)return;
        glBindBuffer(GL_ARRAY_BUFFER,buffers[i]);glVertexAttribPointer(position,3,GL_FLOAT,false,24,0);
        glVertexAttribPointer(color,3,GL_FLOAT,false,24,12);glDrawArrays(GL_TRIANGLES,0,counts[i]);
    }
    void checkpoint(){if(started&&online==null)host.writeSave(QuestNative.save());}
    @Override public void onDrawFrame(GL10 ignored){
        long now=System.nanoTime();float dt=last==0?0:(now-last)*1e-9f;last=now;
        float x,y;synchronized(this){x=dx;y=dy;dx=dy=0;}
        OnlineLink link=online;
        String key;
        if(link==null){
            QuestNative.tick(dt,forward,strafe,x,y);
            while((key=actions.poll())!=null)QuestNative.action(key);
        }else{
            link.input(forward,strafe,x,y);
            while((key=actions.poll())!=null)link.action(key);
            org.json.JSONObject r;
            while((r=link.snapshots.poll())!=null){
                networkStatus=r.optString("status")+" | Online "+r.optInt("online");
                QuestNative.online(r.optString("state"),r.optString("terrain"),r.optString("edits"),networkStatus);
                final org.json.JSONObject snapshot=r;
                host.runOnUiThread(()->host.onlineInfo(snapshot));
            }
            QuestNative.onlineCamera(dt);
            if(link.error!=null)networkStatus="Desconectado: "+link.error;
        }
        for(float i:QuestNative.dirty())pending[(int)i]=true;
        float[] f=QuestNative.frame();int nearest=-1;float best=Float.MAX_VALUE;
        for(int i=0;i<16;i++)if(pending[i]){
            float a=(i%4)*16+8-f[0],b=(i/4)*16+8-f[2],d=a*a+b*b;
            if(d<best){best=d;nearest=i;}
        }
        if(nearest>=0){upload(nearest,QuestNative.mesh(nearest),GL_STATIC_DRAW);pending[nearest]=false;}
        float co=(float)Math.cos(f[3]),si=(float)Math.sin(f[3]),cp=(float)Math.cos(f[4]),sp=(float)Math.sin(f[4]);
        Matrix.setLookAtM(view,0,f[0],f[1],f[2],f[0]+co*cp,f[1]+sp,f[2]+si*cp,0,1,0);
        Matrix.multiplyMM(matrix,0,projection,0,view,0);
        boolean dark=f[5]>0;
        glClearColor(dark?.12f:.77f,dark?.14f:.68f,dark?.23f:.55f,1);
        glClear(GL_COLOR_BUFFER_BIT|GL_DEPTH_BUFFER_BIT);
        glUseProgram(program);glUniformMatrix4fv(mvp,1,false,matrix,0);glUniform3f(eye,f[0],f[1],f[2]);glUniform1f(night,f[5]);
        glEnableVertexAttribArray(position);glEnableVertexAttribArray(color);
        for(int i=0;i<16;i++){float a=(i%4)*16+8-f[0],b=(i/4)*16+8-f[2];if(a*a+b*b<58*58)draw(i);}
        // Dynamic actor buffer, updated only every 100 ms.
        if(now-hudTime>100_000_000L){upload(16,QuestNative.actors(),GL_DYNAMIC_DRAW);hudTime=now;
            String msg=online==null?QuestNative.status():networkStatus;host.runOnUiThread(()->host.hud(f,msg));}
        if(saved==0)saved=now;else if(now-saved>30_000_000_000L){checkpoint();saved=now;}
        draw(16);glDisableVertexAttribArray(position);glDisableVertexAttribArray(color);
    }
}
