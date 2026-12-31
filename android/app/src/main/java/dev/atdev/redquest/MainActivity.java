package dev.atdev.redquest;
import android.app.Activity;
import android.app.AlertDialog;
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
    private GLSurfaceView screen;private QuestRenderer renderer;private TextView stats,message,cross;private final Button[] slots=new Button[5];
    private AtomicFile file;
    private String quests="",guild="";
    private org.json.JSONArray market=new org.json.JSONArray();
    private org.json.JSONObject party,dungeon,gear;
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
        try{renderer=new QuestRenderer(this,asset("world.rb")+"\n"+asset("session.rb")+"\n"+asset("online_view.rb")+"\n"+asset("topdown.rb"));}catch(IOException e){throw new IllegalStateException(e);}
        FrameLayout root=new FrameLayout(this);screen=new GLSurfaceView(this);screen.setEGLContextClientVersion(2);screen.setEGLConfigChooser(8,8,8,0,16,0);screen.setPreserveEGLContextOnPause(true);screen.setRenderer(renderer);
        root.addView(screen,new FrameLayout.LayoutParams(-1,-1));screen.setOnTouchListener((v,event)->touch(event));
        stats=label("RedQuest · Cargando mundo");message=label("");place(root,stats,-2,-2,Gravity.TOP|Gravity.LEFT,8,6);
        place(root,message,-2,-2,Gravity.BOTTOM|Gravity.LEFT,8,52);
        cross=label("+");cross.setBackgroundColor(Color.TRANSPARENT);cross.setTextSize(24);cross.setGravity(Gravity.CENTER);place(root,cross,34,34,Gravity.CENTER,0,0);
        TextView movement=label("↕  MOVER  ↔");movement.setGravity(Gravity.CENTER);movement.setTextColor(0xDFFFFFFF);place(root,movement,112,80,Gravity.BOTTOM|Gravity.LEFT,14,90);
        LinearLayout hotbar=new LinearLayout(this);String[] names={"Arcilla","Roca","Cobre","Cristal","Baliza"};
        for(int i=0;i<5;i++){slots[i]=button(names[i],""+(i+1));final String k=""+(i+1);slots[i].setOnClickListener(v->renderer.actions.add(k));hotbar.addView(slots[i],new LinearLayout.LayoutParams(dp(74),dp(44)));}
        place(root,hotbar,-2,44,Gravity.BOTTOM|Gravity.CENTER_HORIZONTAL,0,4);
        LinearLayout actions=new LinearLayout(this);actions.setOrientation(LinearLayout.VERTICAL);
        for(String[] pair:new String[][]{{"Extraer","x"},{"Poner","e"},{"Fabricar","c"},{"Comer","f"},{"Habilidad","t"}})actions.addView(button(pair[0],pair[1]),new LinearLayout.LayoutParams(dp(84),dp(43)));
        place(root,actions,84,-2,Gravity.RIGHT|Gravity.CENTER_VERTICAL,10,0);
        Button save=button("Guardar","");save.setOnClickListener(v->screen.queueEvent(()->renderer.checkpoint()));place(root,save,84,44,Gravity.TOP|Gravity.RIGHT,10,5);
        Button online=button("Online","");online.setOnClickListener(v->onlineMenu());place(root,online,84,40,Gravity.TOP|Gravity.RIGHT,10,51);

        setContentView(root);
    }
    void onlineInfo(org.json.JSONObject response){quests=response.optJSONArray("quests")==null?"":response.optJSONArray("quests").toString();guild=response.optString("guild");if(response.optJSONArray("market")!=null)market=response.optJSONArray("market");party=response.optJSONObject("party");dungeon=response.optJSONObject("dungeon");gear=response.optJSONObject("gear");}
    private void onlineMenu(){
        if(renderer.online==null){
            LinearLayout layout=new LinearLayout(this);layout.setOrientation(LinearLayout.VERTICAL);
            EditText address=new EditText(this);address.setHint("IP del servidor (LAN)");
            EditText port=new EditText(this);port.setHint("Puerto");port.setText("4190");port.setInputType(2);
            EditText name=new EditText(this);name.setHint("Nombre de personaje");
            Spinner role=new Spinner(this);role.setAdapter(new ArrayAdapter<>(this,android.R.layout.simple_spinner_dropdown_item,new String[]{"explorer","guardian","artisan"}));
            layout.addView(address);layout.addView(port);layout.addView(name);layout.addView(role);
            new AlertDialog.Builder(this).setTitle("RedQuest Online · LAN privada").setView(layout).setMessage("Conéctate únicamente a un servidor propio o de confianza.").setNegativeButton("Cancelar",null).setPositiveButton("Entrar",(d,w)->{
                try{
                    int p=Integer.parseInt(port.getText().toString());if(p<1||p>65535)throw new IllegalArgumentException();
                    String n=name.getText().toString();if(!n.matches("[a-zA-Z0-9_]{3,20}"))throw new IllegalArgumentException();
                    OnlineLink link=new OnlineLink(this,address.getText().toString().trim(),p,n,role.getSelectedItem().toString());
                    screen.queueEvent(()->{renderer.checkpoint();renderer.actions.clear();renderer.online=link;link.start();});
                }catch(Exception e){Toast.makeText(this,"Revisa el nombre y el puerto",Toast.LENGTH_LONG).show();}
            }).show();
        }else{
            String[] options={"Viajar (campamento)","Reclamar misión","Comprar ración (5 oro)","Vender cobre (+3 oro)","Misiones y gremio","Crear gremio (15 oro)","Unirse a gremio","Mercado de jugadores","Aventuras y equipo","Salir del juego online"};
            new AlertDialog.Builder(this).setTitle("RedQuest Online").setItems(options,(d,i)->{
                OnlineLink link=renderer.online;if(link==null)return;
                if(i<4)link.action(new String[]{"p","r","b","v"}[i]);
                else if(i==4)new AlertDialog.Builder(this).setTitle("Misiones").setMessage(quests+"\nGremio: "+guild).setPositiveButton("OK",null).show();
                else if(i==5||i==6){
                    EditText field=new EditText(this);field.setHint("Nombre del gremio");
                    new AlertDialog.Builder(this).setTitle(options[i]).setView(field).setNegativeButton("Cancelar",null).setPositiveButton("Aceptar",(a,b)->link.guild(i==5?"guild_create":"guild_join",field.getText().toString())).show();
                }else if(i==7){marketMenu(link);
                }else if(i==8){adventureMenu(link);
                }else{
                    // The offline save was never overwritten by online state.
                    link.close();finish();
                }
            }).show();
        }
    }
    private void sendAdventure(OnlineLink link,String op,String field,String value){
        try{org.json.JSONObject cmd=new org.json.JSONObject().put("op",op);if(field!=null)cmd.put(field,value);link.command(cmd);}
        catch(Exception e){Toast.makeText(this,"Orden inválida",Toast.LENGTH_SHORT).show();}
    }
    private void adventureMenu(OnlineLink link){
        String summary=party==null?"Sin grupo":"Grupo: "+party.optString("code")+" · "+party.optJSONArray("members");
        if(dungeon!=null)summary+="\n"+dungeon.optString("name")+" · enemigos "+dungeon.optInt("remaining")+" · jefe "+dungeon.optInt("boss_hp")+" HP";
        if(gear!=null)summary+="\nArma "+gear.optInt("weapon")+" | Armadura "+gear.optInt("armor")+" | Runas "+gear.optInt("runes");
        String[] options={"Crear grupo","Unirse a grupo","Dejar grupo","Cripta de Ceniza (nivel 1)","Ciudadela de Cristal (nivel 3)","Salir de mazmorra","Mejorar arma","Mejorar armadura","Usar habilidad"};
        new AlertDialog.Builder(this).setTitle("Aventuras y equipo\n"+summary).setItems(options,(d,i)->{
            switch(i){
                case 0:sendAdventure(link,"party_create",null,null);break;
                case 1:
                    EditText code=new EditText(this);code.setHint("Código de grupo");
                    new AlertDialog.Builder(this).setTitle("Unirse a grupo").setView(code).setNegativeButton("Cancelar",null).setPositiveButton("Unirse",(a,b)->sendAdventure(link,"party_join","code",code.getText().toString().trim())).show();break;
                case 2:sendAdventure(link,"party_leave",null,null);break;
                case 3:sendAdventure(link,"dungeon_enter","kind","crypt");break;
                case 4:sendAdventure(link,"dungeon_enter","kind","citadel");break;
                case 5:sendAdventure(link,"dungeon_exit",null,null);break;
                case 6:sendAdventure(link,"gear_craft","kind","weapon");break;
                case 7:sendAdventure(link,"gear_craft","kind","armor");break;
                case 8:sendAdventure(link,"skill",null,null);break;
            }
        }).setNegativeButton("Volver",null).show();
    }
    private void marketMenu(OnlineLink link){
        StringBuilder list=new StringBuilder();
        for(int i=0;i<market.length();i++){
            org.json.JSONObject o=market.optJSONObject(i);
            if(o!=null)list.append("#").append(o.optString("id")).append(" ").append(o.optString("seller")).append(" · Material ").append(o.optInt("item")).append(" x").append(o.optInt("qty")).append(" · ").append(o.optInt("price")).append(" oro\n");
        }
        new AlertDialog.Builder(this).setTitle("Mercado · solo en campamento").setMessage(list.length()==0?"Sin ofertas":list.toString())
            .setNeutralButton("Vender",(d,w)->marketCommand(link,"market_list")).setPositiveButton("Comprar",(d,w)->marketCommand(link,"market_buy")).setNegativeButton("Cancelar oferta",(d,w)->marketCommand(link,"market_cancel")).show();
    }
    private void marketCommand(OnlineLink link,String op){
        EditText field=new EditText(this);field.setHint(op.equals("market_list")?"Material (1–5), cantidad, precio":"ID de oferta");
        new AlertDialog.Builder(this).setTitle("Mercado").setView(field).setNegativeButton("Atrás",null).setPositiveButton("Confirmar",(d,w)->{
            try{
                org.json.JSONObject cmd=new org.json.JSONObject().put("op",op);
                if(op.equals("market_list")){
                    String[] a=field.getText().toString().trim().split("[, ]+");if(a.length!=3)throw new IllegalArgumentException();
                    cmd.put("item",Integer.parseInt(a[0])).put("qty",Integer.parseInt(a[1])).put("price",Integer.parseInt(a[2]));
                }else cmd.put("id",field.getText().toString().trim());
                link.command(cmd);
            }catch(Exception e){Toast.makeText(this,"Datos incorrectos",Toast.LENGTH_SHORT).show();}
        }).show();
    }
    private boolean touch(MotionEvent e){
        int a=e.getActionMasked(),i=e.getActionIndex(),id=e.getPointerId(i);
        if(a==MotionEvent.ACTION_DOWN||a==MotionEvent.ACTION_POINTER_DOWN){
            float x=e.getX(i),y=e.getY(i);if(x<screen.getWidth()*.42f&&move<0){move=id;ox=x;oy=y;}else if(aim<0){aim=id;lx=x;ly=y;if(renderer.online!=null)renderer.look((x-screen.getWidth()/2f)*.006f,(screen.getHeight()/2f-y)*.006f);}
        }else if(a==MotionEvent.ACTION_MOVE){
            for(int j=0;j<e.getPointerCount();j++){int p=e.getPointerId(j);float x=e.getX(j),y=e.getY(j);
                if(p==move){renderer.strafe=Math.max(-1,Math.min(1,(x-ox)/dp(45)));renderer.forward=Math.max(-1,Math.min(1,(oy-y)/dp(45)));}
                if(p==aim){renderer.look((x-lx)*.006f,(ly-y)*.006f);lx=x;ly=y;}
            }
        }else if(a==MotionEvent.ACTION_UP||a==MotionEvent.ACTION_POINTER_UP){if(id==move){move=-1;renderer.forward=renderer.strafe=0;}if(id==aim)aim=-1;}
        else if(a==MotionEvent.ACTION_CANCEL){move=aim=-1;renderer.forward=renderer.strafe=0;}return true;
    }
    void hud(float[] f,String msg){cross.setVisibility(renderer.online!=null?View.INVISIBLE:View.VISIBLE);stats.setText("REDQUEST   Vida "+(int)f[6]+"  |  Hambre "+(int)f[7]+"  |  Balizas "+(int)f[10]+"/3  |  Raciones "+(int)f[9]);message.setText(msg);
        String[] names={"Arcilla","Roca","Cobre","Cristal","Baliza"};for(int i=0;i<5;i++){slots[i].setText(names[i]+" "+(int)f[11+i]);slots[i].setSelected((int)f[8]==i+1);slots[i].setAlpha((int)f[8]==i+1?1f:.72f);}}
    @Override protected void onPause(){super.onPause();renderer.forward=renderer.strafe=0;if(renderer.online!=null)renderer.online.input(0,0,0,0);CountDownLatch done=new CountDownLatch(1);screen.queueEvent(()->{try{renderer.checkpoint();}finally{done.countDown();}});try{done.await(700,TimeUnit.MILLISECONDS);}catch(InterruptedException e){Thread.currentThread().interrupt();}screen.onPause();}
    @Override protected void onDestroy(){if(renderer!=null&&renderer.online!=null)renderer.online.close();super.onDestroy();}
    @Override protected void onResume(){super.onResume();if(screen!=null)screen.onResume();}
}
