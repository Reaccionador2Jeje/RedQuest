# GPU desktop renderer: SDL2 and OpenGL loaded through Ruby's standard Fiddle.
require 'fiddle'
require_relative 'topdown'

class DesktopQuest
  I=Fiddle::TYPE_INT
  P=Fiddle::TYPE_VOIDP
  F=Fiddle::TYPE_FLOAT
  D=Fiddle::TYPE_DOUBLE
  V=Fiddle::TYPE_VOID
  def initialize(game,path,online: nil)
    @session,@path=QuestSession.new(game),path
    @online=online
    @command_text=nil
    @command_feedback=''
    @sdl=nil
    %w[libSDL2-2.0.so.0 libSDL2.so SDL2.dll libSDL2.dylib].each do |name|
      begin
        @sdl=Fiddle.dlopen(name)
        break
      rescue Fiddle::DLError
      end
    end
    raise 'SDL2 no disponible: instala libsdl2-2.0-0 o SDL2.dll' unless @sdl
    @functions={}
    s('SDL_Init',[I],I,0x20)==0 or raise 'SDL_Init falló'
    s('SDL_GL_SetAttribute',[I,I],I,17,2)
    s('SDL_GL_SetAttribute',[I,I],I,18,1)
    s('SDL_GL_SetAttribute',[I,I],I,6,16)
    @window=s('SDL_CreateWindow',[P,I,I,I,I,I],P,'RedQuest 0.4.0',0x2FFF0000,0x2FFF0000,960,540,0x26)
    raise 'No se pudo abrir OpenGL' if @window.null?
    @context=s('SDL_GL_CreateContext',[P],P,@window)
    raise 'No se pudo crear contexto GL 2.1' if @context.null?
    s('SDL_GL_SetSwapInterval',[I],I,1)
    s('SDL_SetRelativeMouseMode',[I],I,@online ? 0 : 1)
    @keys={}
    @buffer=Fiddle::Pointer.malloc(64)
    ids=Fiddle::Pointer.malloc(17*4)
    g('glGenBuffers',[I,P],V,17,ids)
    @buffers=ids[0,68].unpack('L*')
    @counts=Array.new(17,0)
    @pending=(0...16).to_a
    g('glEnable',[I],V,0x0B71)
    g('glEnable',[I],V,0x0B44)
    @running=true
  rescue Exception
    close
    raise
  end

  def s(name,args,ret,*vals)
    (@functions[name] ||= Fiddle::Function.new(@sdl[name],args,ret)).call(*vals)
  end
  def g(name,args,ret,*vals)
    unless @functions[name]
      ptr=s('SDL_GL_GetProcAddress',[P],P,name)
      raise "OpenGL no proporciona #{name}" if ptr.null?
      @functions[name]=Fiddle::Function.new(ptr,args,ret)
    end
    @functions[name].call(*vals)
  end
  def upload(i,data,usage=0x88E4)
    bytes=data.pack('f*')
    g('glBindBuffer',[I,I],V,0x8892,@buffers[i])
    g('glBufferData',[I,Fiddle::TYPE_INTPTR_T,P,I],V,0x8892,bytes.bytesize,bytes,usage)
    @counts[i]=data.size/6
  end
  def draw(i)
    return if @counts[i]==0
    g('glBindBuffer',[I,I],V,0x8892,@buffers[i])
    g('glVertexPointer',[I,I,I,P],V,3,0x1406,24,0)
    g('glColorPointer',[I,I,I,P],V,3,0x1406,24,12)
    g('glDrawArrays',[I,I,I],V,4,0,@counts[i])
  end
  def event
    dx=dy=0.0
    while s('SDL_PollEvent',[P],I,@buffer)>0
      type=@buffer[0,4].unpack1('L')
      case type
      when 0x100 then @running=false
      when 0x300,0x301
        key=@buffer[20,4].unpack1('l')
        down=type==0x300
        @keys[key]=down unless @command_text
        next unless down && @buffer[13,1].unpack1('C')==0
        if @command_text
          case key
          when 13
            @command_feedback=@online.text_command(@command_text) ? 'Orden enviada' : 'Comandos: party / join CODIGO / crypt / citadel / exit / weapon / armor / skill'
            @command_text=nil;s('SDL_StopTextInput',[],V)
            s('SDL_SetRelativeMouseMode',[I],I,(@online || @captured) ? 0 : 1)
          when 27
            @command_text=nil;s('SDL_StopTextInput',[],V)
            s('SDL_SetRelativeMouseMode',[I],I,(@online || @captured) ? 0 : 1)
          when 8 then @command_text.chop!
          end
          next
        elsif @online && key==13
          @command_text='';@keys.clear
          s('SDL_SetRelativeMouseMode',[I],I,0)
          s('SDL_StartTextInput',[],V)
          next
        end
        if [27,113].include?(key)
          @running=false
        elsif key==109
          @session.game.save(@path) unless @online
        elsif key==9
          @captured=!@captured
          s('SDL_SetRelativeMouseMode',[I],I,(@online || @captured) ? 0 : 1)
        elsif key.between?(49,53) || [120,101,99,102,32,112,114,98,118,116].include?(key)
          perform(key.chr)
        end
      when 0x303
        if @command_text
          incoming=@buffer[12,32].split("\x00",2)[0].to_s
          @command_text=(@command_text+incoming.gsub(/[^a-zA-Z0-9_ ]/,''))[0,100]
        end
      when 0x400
        if !@online && !@captured && !@command_text
          dx+=@buffer[28,4].unpack1('l')*0.003
          dy-=@buffer[32,4].unpack1('l')*0.003
        end
      when 0x401
        button=@buffer[16,1].unpack1('C')
        if [1,3].include?(button) && !@captured && !@command_text
          if @online
            dim=Fiddle::Pointer.malloc(8)
            s('SDL_GetWindowSize',[P,P,P],V,@window,dim,dim+4)
            w,h=dim[0,8].unpack('l2')
            dx+=(@buffer[20,4].unpack1('l')-w/2)*0.01
            dy+=(h/2-@buffer[24,4].unpack1('l'))*0.01
            @online.input(0,0,dx,dy)
            dx=dy=0.0
          end
          perform(button==1 ? 'x' : 'e')
        end
      end
    end
    [dx,dy]
  end

  def perform(key)
    @online ? @online.action(key) : @session.action(key)
  end
  def run
    last=Process.clock_gettime(Process::CLOCK_MONOTONIC)
    hud=0
    saved=last
    while @running
      now=Process.clock_gettime(Process::CLOCK_MONOTONIC)
      dx,dy=event
      forward=(@keys[119] ? 1 : 0)-(@keys[115] ? 1 : 0)
      strafe=(@keys[100] ? 1 : 0)-(@keys[97] ? 1 : 0)
      if @online
        @online.input(forward,strafe,dx,dy)
        @online.drain.each do |r|
          extra=[]
          extra << "Grupo #{r['party']['code']} (#{r['party']['members'].size}/4)" if r['party']
          extra << "Enemigos #{r['dungeon']['remaining']} | Jefe #{r['dungeon']['boss_hp']} HP" if r['dungeon']
          extra << "Arma #{r['gear']['weapon']} Armadura #{r['gear']['armor']} Runas #{r['gear']['runes']}" if r['gear']
          @session.online_apply(r['state'],r['terrain'],r['edits'],r['status']+" | Online #{r['online']} | "+extra.join(' / '))
        end
        @session.online_camera(now-last)
        if @online.error
          s('SDL_SetWindowTitle',[P,P],V,@window,"Desconectado: #{@online.error}")
          break
        end
      else
        @session.update(now-last,forward,strafe,dx,dy)
      end
      last=now
      f=@session.frame
      @pending |= @session.dirty
      unless @pending.empty?
        i=@pending.min_by { |n| (n%4*16+8-f[0])**2+(n/4*16+8-f[2])**2 }
        upload(i,@online ? @session.top_mesh(i) : @session.mesh(i))
        @pending.delete(i)
      end
      if now-hud>(@online ? 0.065 : 0.12)
        upload(16,@online ? @session.top_actors : @session.actors,0x88E8)
        title=@command_text ? "RedQuest | Comando: #{@command_text}_" : "RedQuest | Vida #{f[6]} | #{@session.status} | #{@command_feedback} | Enter: comandos"
        s('SDL_SetWindowTitle',[P,P],V,@window,title)
        hud=now
      end
      if now-saved>30
        @session.game.save(@path) unless @online
        saved=now
      end
      render(f)
      s('SDL_GL_SwapWindow',[P],V,@window)
    end
  ensure
    @session.game.save(@path) if @session && !@online
    @online&.close
    close
  end

  def render(f)
    dim=Fiddle::Pointer.malloc(8)
    s('SDL_GL_GetDrawableSize',[P,P,P],V,@window,dim,dim+4)
    w,h=dim[0,8].unpack('l2')
    return if w<=0 || h<=0
    g('glViewport',[I,I,I,I],V,0,0,w,h)
    return render_topdown(f,w,h) if @online
    sky=f[5]==1 ? [0.12,0.14,0.23,1.0] : [0.77,0.68,0.55,1.0]
    g('glClearColor',[F,F,F,F],V,*sky)
    g('glClear',[I],V,0x4100)
    g('glEnable',[I],V,0x0B71)
    g('glEnable',[I],V,0x0B44)
    g('glEnable',[I],V,0x0B60)
    g('glFogi',[I,I],V,0x0B65,0x2601)
    g('glFogf',[I,F],V,0x0B63,22.0)
    g('glFogf',[I,F],V,0x0B64,54.0)
    g('glFogfv',[I,P],V,0x0B66,sky.pack('f*'))
    g('glMatrixMode',[I],V,0x1701)
    g('glLoadIdentity',[],V)
    top=0.06*Math.tan(35*Math::PI/180);right=top*w/h
    g('glFrustum',[D,D,D,D,D,D],V,-right,right,-top,top,0.06,72.0)
    g('glMatrixMode',[I],V,0x1700)
    g('glLoadIdentity',[],V)
    g('glRotatef',[F,F,F,F],V,-f[4]*180/Math::PI,1,0,0)
    g('glRotatef',[F,F,F,F],V,90+f[3]*180/Math::PI,0,1,0)
    g('glTranslatef',[F,F,F],V,-f[0],-f[1],-f[2])
    g('glEnableClientState',[I],V,0x8074)
    g('glEnableClientState',[I],V,0x8076)
    16.times { |i| draw(i) if (i%4*16+8-f[0])**2+(i/4*16+8-f[2])**2<58**2 }
    draw(16)
    g('glDisableClientState',[I],V,0x8074)
    g('glDisableClientState',[I],V,0x8076)
    g('glBindBuffer',[I,I],V,0x8892,0)
    [0x0B71,0x0B44,0x0B60].each { |cap| g('glDisable',[I],V,cap) }
    g('glMatrixMode',[I],V,0x1701);g('glLoadIdentity',[],V)
    g('glOrtho',[D,D,D,D,D,D],V,0,w,h,0,-1,1)
    g('glMatrixMode',[I],V,0x1700);g('glLoadIdentity',[],V)
    rect(w/2-8,h/2-1,16,2,[1,1,1]);rect(w/2-1,h/2-8,2,16,[1,1,1])
    rect(12,12,104,12,[0.2,0.1,0.12]);rect(14,14,[f[6],100].min,8,[0.9,0.16,0.20])
    rect(12,29,104,12,[0.2,0.1,0.12]);rect(14,31,f[7],8,[0.95,0.7,0.22])
    5.times do |i|
      x=w/2-135+i*54
      rect(x,h-55,50,45,f[8]==i+1 ? [0.9,0.74,0.4] : [0.2,0.18,0.2])
      rect(x+4,h-51,42,35,RedQuest::COLORS[i+1].map { |c| c/255.0 })
      rect(x+4,h-17,[f[11+i]*2,42].min,4,[1,1,1])
    end
  end
  def render_topdown(f,w,h)
    g('glClearColor',[F,F,F,F],V,0.10,0.12,0.16,1.0)
    g('glClear',[I],V,0x4100)
    [0x0B71,0x0B44,0x0B60].each { |cap| g('glDisable',[I],V,cap) }
    half=9.0;wide=half*w/h
    g('glMatrixMode',[I],V,0x1701);g('glLoadIdentity',[],V)
    g('glOrtho',[D,D,D,D,D,D],V,f[0]-wide,f[0]+wide,f[2]+half,f[2]-half,-1,1)
    g('glMatrixMode',[I],V,0x1700);g('glLoadIdentity',[],V)
    g('glEnableClientState',[I],V,0x8074);g('glEnableClientState',[I],V,0x8076)
    16.times do |i|
      draw(i) if (i%4*16+8-f[0]).abs<wide+9 && (i/4*16+8-f[2]).abs<half+9
    end
    draw(16)
    g('glDisableClientState',[I],V,0x8074);g('glDisableClientState',[I],V,0x8076)
    g('glBindBuffer',[I,I],V,0x8892,0)
    g('glMatrixMode',[I],V,0x1701);g('glLoadIdentity',[],V)
    g('glOrtho',[D,D,D,D,D,D],V,0,w,h,0,-1,1)
    g('glMatrixMode',[I],V,0x1700);g('glLoadIdentity',[],V)
    # Classic dark framed HUD.
    rect(7,7,150,42,[0.11,0.14,0.19])
    rect(12,12,140,12,[0.25,0.19,0.21]);rect(12,12,140*[f[6]/125.0,1].min,12,[0.80,0.18,0.24])
    rect(12,31,140,10,[0.25,0.19,0.21]);rect(12,31,1.4*f[7],10,[0.91,0.65,0.22])
    5.times do |i|
      x=w/2-135+i*54
      rect(x,h-55,50,45,f[8]==i+1 ? [0.9,0.74,0.4] : [0.2,0.18,0.2])
      rect(x+4,h-51,42,35,QuestSession::MAP_COLORS[i+1])
      rect(x+4,h-17,[f[11+i]*2,42].min,4,[1,1,1])
    end
  end
  def rect(x,y,w,h,c)
    g('glColor3f',[F,F,F],V,*c)
    g('glBegin',[I],V,7)
    [[x,y],[x+w,y],[x+w,y+h],[x,y+h]].each { |a,b| g('glVertex2f',[F,F],V,a,b) }
    g('glEnd',[],V)
  end
  def close
    return unless @sdl
    s('SDL_GL_DeleteContext',[P],V,@context) if @context && !@context.null?
    s('SDL_DestroyWindow',[P],V,@window) if @window && !@window.null?
    s('SDL_Quit',[],V)
  end
end
