# Minimal X11 client. All drawing happens in a back buffer.
require 'socket'
require 'stringio'

class Window
  WIDTH = 800
  HEIGHT = 500
  KEYS = {9=>'q',10=>'1',11=>'2',12=>'3',13=>'4',14=>'5',24=>'q',
          25=>'w',26=>'e',31=>'i',38=>'a',39=>'s',40=>'d',44=>'j',
          45=>'k',46=>'l',53=>'x',54=>'c',41=>'f',58=>'m',65=>' '}

  def cookie(number)
    path = ENV.fetch('XAUTHORITY',File.join(Dir.home,'.Xauthority'))
    return ''.b unless File.file?(path)
    io = StringIO.new(File.binread(path))
    until io.eof?
      io.read(2)
      _,display,method,token = 4.times.map { io.read(io.read(2).unpack1('n')) }
      return token if (display.empty? || display == number) && method == 'MIT-MAGIC-COOKIE-1'
    end
    ''.b
  end

  def initialize
    match = ENV['DISPLAY'].to_s.match(/\A(127\.0\.0\.1|unix)?:(\d+)(?:\.0)?\z/)
    abort 'RedQuest necesita X11 o XWayland local.' unless match
    n = match[2]
    @io = match[1] == '127.0.0.1' ? TCPSocket.new(match[1],6000+n.to_i) : UNIXSocket.new("/tmp/.X11-unix/X#{n}")
    token = cookie(n)
    auth = token.empty? ? '' : 'MIT-MAGIC-COOKIE-1'
    @io.write([108,0,11,0,auth.size,token.size,0].pack('CCv5')+pad(auth)+pad(token))
    header = @io.read(8)
    info = @io.read(header.unpack1('@6v')*4)
    raise 'X11 rechazó la conexión. Comprueba XAUTHORITY.' unless header.getbyte(0)==1
    base = info.unpack1('@4V')
    screen = 32 + ((info.unpack1('@16v')+3)&~3) + info.getbyte(21)*8
    root = info.unpack1("@#{screen}V")
    raise 'Se necesita X11 TrueColor de 24 bits' unless info.getbyte(screen+38)==24 && info.getbyte(22)==0
    @win,@gc,@back = base+1,base+2,base+3
    send_packet(1,0,[@win,root,0,0,WIDTH,HEIGHT,0,1,0,2048,1|2|4|64|32768|2097152].pack('V2v6V3'))
    send_packet(53,24,[@back,@win,WIDTH,HEIGHT].pack('V2v2'))
    send_packet(55,0,[@gc,@win,0].pack('V3'))
    title = 'RedQuest'
    send_packet(18,0,[@win,39,31,8,title.size].pack('V5')+title)
    protocols = atom('WM_PROTOCOLS')
    @delete = atom('WM_DELETE_WINDOW')
    send_packet(18,0,[@win,protocols,4,32,1,@delete].pack('V6'))
    send_packet(8,0,[@win].pack('V'))
  end

  def pad(s)
    s + "\0"*((-s.bytesize)%4)
  end

  def send_packet(code,detail,body='')
    data = pad(body)
    @io.write([code,detail,1+data.bytesize/4].pack('CCv')+data)
  end

  def atom(name)
    send_packet(16,0,[name.size,0].pack('vv')+name)
    reply = @io.read(32)
    raise "X11 error #{reply.getbyte(1)}" unless reply.getbyte(0)==1
    reply.unpack1('@8V')
  end

  def tint(color)
    send_packet(56,0,[@gc,4,color].pack('V3'))
  end

  def box(x,y,w,h,color)
    return unless w>0 && h>0
    tint(color)
    send_packet(70,0,[@back,@gc,x,y,w,h].pack('V2v4'))
  end

  def label(x,y,text,color=0xfff1d2)
    tint(color)
    str = text.encode('ISO-8859-1',undef: :replace).byteslice(0,125)
    send_packet(74,0,[@back,@gc,x,y,str.size,0].pack('V2v2CC')+str.b)
  end

  def present(rows,scale)
    rows.each_slice(64/scale).with_index do |slice,i|
      bytes = slice.map { |row| row.pack('V*')*scale }.join
      send_packet(72,2,[@back,@gc,WIDTH,slice.size*scale,0,i*64,0,24,0].pack('V2v4CCv')+bytes)
    end
    yield
    send_packet(62,0,[@back,@win,@gc,0,0,0,0,WIDTH,HEIGHT].pack('V3v6'))
  end

  def event(timeout)
    return unless IO.select([@io],nil,nil,timeout)
    data = @io.read(32)
    return 'q' unless data
    case data.getbyte(0)&127
    when 0 then raise "X11 error #{data.getbyte(1)}, request #{data.getbyte(10)}"
    when 2 then [:down, KEYS[data.getbyte(1)]]
    when 3 then [:up, KEYS[data.getbyte(1)]]
    when 6 then [:motion, *data.unpack('@24s<2')]
    when 10 then :blur
    when 4 then {1=>'x',3=>'e',4=>'i',5=>'k'}[data.getbyte(1)]
    when 12 then :refresh
    when 33 then 'q' if data.unpack1('@12V')==@delete
    end
  end

  def center_pointer
    send_packet(41,0,[0,@win,0,0,0,0,WIDTH/2,HEIGHT/2].pack('V2v6'))
  end

  def bell
    send_packet(104,0)
  end
end
