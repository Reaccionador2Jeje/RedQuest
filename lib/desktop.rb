# GPU desktop renderer: SDL2 and OpenGL loaded through Ruby's standard Fiddle.
require 'fiddle'

class DesktopQuest
  I=Fiddle::TYPE_INT
  P=Fiddle::TYPE_VOIDP
  F=Fiddle::TYPE_FLOAT
  D=Fiddle::TYPE_DOUBLE
  V=Fiddle::TYPE_VOID
  def initialize(game,path,online: nil)
    @session,@path=QuestSession.new(game),path
    @online=online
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
    @window=s('SDL_CreateWindow',[P,I,I,I,I,I],P,'RedQuest 0.3.0',0x2FFF0000,0x2FFF0000,960,540,0x26)
    raise 'No se pudo abrir OpenGL' if @window.null?
    @context=s('SDL_GL_CreateContext',[P],P,@window)
    raise 'No se pudo crear contexto GL 2.1' if @context.null?
    s('SDL_GL_SetSwapInterval',[I],I,1)
    s('SDL_SetRelativeMouseMode',[I],I,1)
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
        @keys[key]=down
        next unless down && @buffer[13,1].unpack1('C')==0
        if [27,113].include?(key)
          @running=false
        elsif key==109
          @session.game.save(@path) unless @online
        elsif key==9
          @captured=!@captured
          s('SDL_SetRelativeMouseMode',[I],I,@captured ? 0 : 1)
        elsif key.between?(49,53) || [120,101,99,102,32,112,114,98,118].include?(key)
          perform(key.chr)
        end
      when 0x400
        if !@captured
          dx+=@buffer[28,4].unpack1('l')*0.003
          dy-=@buffer[32,4].unpack1('l')*0.003
        end
      when 0x401
        button=@buffer[16,1].unpack1('C')
        perform(button==1 ? 'x' : 'e') if [1,3].include?(button) && !@captured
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
          @session.online_apply(r['state'],r['terrain'],r['edits'],r['status']+" | Online #{r['online']} | "+r['quests'].join(' / '))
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
        upload(i,@session.mesh(i))
        @pending.delete(i)
      end
      if now-hud>0.12
        upload(16,@session.actors,0x88E8)
        s('SDL_SetWindowTitle',[P,P],V,@window,"RedQuest | Vida #{f[6]} | Hambre #{f[7]} | Balizas #{f[10]}/3 | #{@session.status}")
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
