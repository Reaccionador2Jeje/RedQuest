require_relative 'gl_terrain'
module RQX
  extend Fiddle::Importer
  dlload 'libX11.so.6'
  extern 'void* XOpenDisplay(char*)'
  extern 'int XDefaultScreen(void*)'
  extern 'unsigned long XRootWindow(void*,int)'
  extern 'unsigned long XCreateColormap(void*,unsigned long,void*,int)'
  extern 'unsigned long XCreateWindow(void*,unsigned long,int,int,unsigned int,unsigned int,unsigned int,int,unsigned int,void*,unsigned long,void*)'
  extern 'int XMapWindow(void*,unsigned long)'
  extern 'int XStoreName(void*,unsigned long,char*)'
  extern 'int XPending(void*)'
  extern 'int XNextEvent(void*,void*)'
  extern 'int XWarpPointer(void*,unsigned long,unsigned long,int,int,unsigned int,unsigned int,int,int)'
  extern 'int XFlush(void*)'
  extern 'int XBell(void*,int)'
  extern 'unsigned long XInternAtom(void*,char*,int)'
  extern 'int XSetWMProtocols(void*,unsigned long,void*,int)'
end
module RQGL
  extern 'void* glXChooseVisual(void*,int,void*)'
  extern 'void* glXCreateContext(void*,void*,void*,int)'
  extern 'int glXMakeCurrent(void*,unsigned long,void*)'
  extern 'void glXSwapBuffers(void*,unsigned long)'
end
class GLWindow
  def initialize
    raise 'GL backend requires 64-bit Linux' unless Fiddle::SIZEOF_LONG == 8
    @display = RQX.XOpenDisplay(nil)
    raise 'No X11 display' if @display.null?
    screen = RQX.XDefaultScreen(@display)
    root = RQX.XRootWindow(@display,screen)
    visual = RQGL.glXChooseVisual(@display,screen,[4,5,12,24,0].pack('i*'))
    raise 'No compatible GLX visual' if visual.null?
    v = visual[0,24]
    ptr = v.unpack1('Q')
    depth = v.unpack1('@20i')
    cmap = RQX.XCreateColormap(@display,root,ptr,0)
    attrs = "\0"*112
    attrs[72,8] = [1|2|4|64|32768|2097152].pack('Q')
    attrs[96,8] = [cmap].pack('Q')
    @win = RQX.XCreateWindow(@display,root,0,0,800,500,0,depth,1,ptr,(1<<11)|(1<<13),attrs)
    RQX.XStoreName(@display,@win,'RedQuest - OpenGL')
    @delete = RQX.XInternAtom(@display,'WM_DELETE_WINDOW',0)
    RQX.XSetWMProtocols(@display,@win,[@delete].pack('Q'),1)
    RQX.XMapWindow(@display,@win)
    @context = RQGL.glXCreateContext(@display,visual,nil,1)
    raise 'GLX context failed' if @context.null? || RQGL.glXMakeCurrent(@display,@win,@context)==0
    @terrain = GLTerrain.new
    RQGL.glEnable(0x0B71)
  end
  def center_pointer
    RQX.XWarpPointer(@display,0,@win,0,0,0,0,400,250)
    RQX.XFlush(@display)
  end
  def bell
    RQX.XBell(@display,0)
  end
  def event(timeout)
    if RQX.XPending(@display)==0
      sleep(timeout || 0.01)
      return
    end
    e = "\0"*192
    RQX.XNextEvent(@display,e)
    type = e.unpack1('i')
    case type
    when 2,3
      [type==2 ? :down : :up,Window::KEYS[e.unpack1('@84I')]]
    when 4
      {1=>'x',3=>'e',4=>'i',5=>'k'}[e.unpack1('@84I')]
    when 6
      [:motion,*e.unpack('@64i2')]
    when 10 then :blur
    when 33 then 'q' if e.unpack1('@56Q')==@delete
    end
  end
  def render(game,status)
    RQGL.glViewport(0,0,800,500)
    RQGL.glClearColor(*(game.night? ? [0.08,0.12,0.24,1.0] : [0.49,0.69,0.87,1.0]))
    RQGL.glClear(0x4100)
    RQGL.glMatrixMode(0x1701)
    RQGL.glLoadIdentity
    RQGL.glFrustum(-0.08,0.08,-0.05,0.05,0.1,100.0)
    RQGL.glMatrixMode(0x1700)
    RQGL.glLoadIdentity
    state = game.state
    RQGL.glRotatef(-state[4]*180/Math::PI,1,0,0)
    RQGL.glRotatef(90-state[3]*180/Math::PI,0,1,0)
    x,y,z = game.pos
    RQGL.glTranslatef(-x-0.5,-y-1.45,-z-0.5)
    @terrain.draw(game)
    RQGL.glXSwapBuffers(@display,@win)
  end
end
