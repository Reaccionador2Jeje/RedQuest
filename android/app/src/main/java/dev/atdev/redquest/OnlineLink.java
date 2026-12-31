package dev.atdev.redquest;

import android.content.Context;
import android.content.SharedPreferences;
import org.json.JSONObject;
import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.ArrayBlockingQueue;
import java.util.concurrent.ConcurrentLinkedQueue;

final class OnlineLink {
    final ArrayBlockingQueue<JSONObject> snapshots=new ArrayBlockingQueue<>(16);
    private final ConcurrentLinkedQueue<JSONObject> commands=new ConcurrentLinkedQueue<>();
    private final String host,name,role;private final int port;
    private final SharedPreferences local;
    private volatile boolean stopped;volatile String error;
    private volatile Socket socket;private Thread worker;
    private float forward,strafe,dx,dy;
    OnlineLink(Context context,String host,int port,String name,String role){
        this.host=host;this.port=port;this.name=name;this.role=role;
        local=context.getSharedPreferences("redquest_online",Context.MODE_PRIVATE);
    }
    synchronized void input(float f,float s,float x,float y){forward=f;strafe=s;dx+=x;dy+=y;}
    void action(String key){if(commands.size()<24)try{commands.add(new JSONObject().put("op","tick").put("action",key));}catch(Exception ignored){}}
    void command(JSONObject c){if(commands.size()<24)commands.add(c);}
    void guild(String op,String name){if(commands.size()<24)try{commands.add(new JSONObject().put("op",op).put("name",name));}catch(Exception ignored){}}
    private synchronized JSONObject input()throws Exception{
        JSONObject command=commands.poll();
        if(command!=null&&!"tick".equals(command.optString("op")))return command;
        if(command==null)command=new JSONObject().put("op","tick");
        command.put("topdown",true).put("f",forward).put("s",strafe).put("dx",dx).put("dy",dy);dx=dy=0;return command;
    }
    void start(){worker=new Thread(this::run,"RedQuest network");worker.start();}
    private JSONObject exchange(BufferedReader in,BufferedWriter out,JSONObject request)throws Exception{
        out.write(request.toString());out.newLine();out.flush();
        StringBuilder line=new StringBuilder();
        for(int c;(c=in.read())!='\n';){if(c<0)throw new EOFException("Servidor desconectado");if(line.length()>=400000)throw new IOException("Respuesta demasiado grande");line.append((char)c);}
        JSONObject response=new JSONObject(line.toString());
        if(!response.optBoolean("ok"))throw new IOException(response.optString("error","Error del servidor"));
        return response;
    }
    private void run(){
        String key=host+":"+port+"/"+name.toLowerCase(java.util.Locale.ROOT);
        try(Socket connection=new Socket()){
            socket=connection;if(stopped)return;
            connection.connect(new InetSocketAddress(host,port),5000);connection.setSoTimeout(10000);
            BufferedReader in=new BufferedReader(new InputStreamReader(connection.getInputStream(),StandardCharsets.UTF_8));
            BufferedWriter out=new BufferedWriter(new OutputStreamWriter(connection.getOutputStream(),StandardCharsets.UTF_8));
            JSONObject hello=new JSONObject().put("op","login").put("version",3).put("name",name).put("role",role).put("token",local.getString(key,""));
            JSONObject first=exchange(in,out,hello);
            if(first.has("token"))local.edit().putString(key,first.getString("token")).apply();
            snapshots.put(first);
            while(!stopped){snapshots.put(exchange(in,out,input()));Thread.sleep(190);}
        }catch(Exception e){if(!stopped)error=e.getMessage()==null?"Conexión interrumpida":e.getMessage();}
    }
    void close(){stopped=true;try{if(socket!=null)socket.close();}catch(IOException ignored){}if(worker!=null)worker.interrupt();}
}
