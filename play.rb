require 'socket'
require_relative 'window'

# One expedition with a shared pack, health and clock. Each connection
# owns its position and view. Only the server applies world edits.
class Camp
  def initialize(game,path)
    @game,@path = game,path
    @players = {}
    @mutex = Mutex.new
    @revision = 0
  end

  def exchange(socket,key)
    @mutex.synchronize do
      state = @game.state
      @players[socket] ||= state[2,3]
      state[2,3] = @players[socket]
      visitors = @players.reject { |s,_| s==socket }.values.map(&:first)
      if key!='?'
        @game = RedQuest.restore(state)
        @game.visitors = visitors
        @game.step(key)
        @players[socket] = @game.state[2,3]
        @revision += 1
        @game.save(@path)
      end
      JSON.generate([@revision,@game.state.dup.tap { |a| a[2,3]=@players[socket] },visitors,@game.message])
    end
  end

  def serve(socket)
    loop do
      break unless IO.select([socket],nil,nil,90)
      key = socket.read(1)
      break unless key && '?wasdijklxecf12345 '.include?(key)
      socket.puts exchange(socket,key)
    end
  rescue IOError,SystemCallError
    # A closed connection leaves the expedition running.
  ensure
    @mutex.synchronize do
      @players.delete(socket)
      @revision += 1
    end
    socket.close
  end

  def run(listener)
    clients = []
    loop do
      socket = listener.accept
      clients.select!(&:alive?)
      if clients.size>=4
        socket.close
      else
        clients << Thread.new(socket) { |client| serve(client) }
      end
    end
  end
end

class Expedition
  def initialize(host,port)
    @socket = Socket.tcp(host,port,connect_timeout: 5)
  end

  def update(key='?')
    @socket.write(key)
    raise 'Servidor sin respuesta' unless IO.select([@socket],nil,nil,8)
    line = @socket.gets(4_000_000)
    raise 'Servidor lleno o desconectado' unless line
    revision,state,visitors,message = JSON.parse(line)
    return if @revision==revision && @visitors==visitors
    @revision,@visitors = revision,visitors
    game = RedQuest.restore(state)
    game.visitors = visitors
    [game,message]
  end
end

def play(game,client=nil)
  if ENV['REDQUEST_GL']=='1'
    require_relative 'gl_window'
    window = GLWindow.new
  else
    window = Window.new
  end
  sound = true
  status = game.message
  held = {}
  clock = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
  next_move = next_world = next_frame = clock.call
  captured = !client
  window.center_pointer if captured
  loop do
    event = window.event(0.01)
    key = nil
    case event
    when Array
      type, value, y = event
      case type
      when :down
        key = value unless held[value]
        held[value] = true if value
      when :up
        held.delete(value)
      when :motion
        if captured && (value != 400 || y != 250)
          game.look((value-400)*0.003, (250-y)*0.003)
          window.center_pointer
        end
      end
    when :blur
      held.clear
      captured = false
    when String
      key = event
    end
    break if key == 'q'
    if key == 'm'
      sound = !sound
      key = nil
    end
    if key == 'x' && !captured && !client
      captured = true
      window.center_pointer
      key = nil
    end
    now = clock.call
    if now >= next_move
      key ||= %w[w a s d i j k l].find { |k| held[k] }
      next_move = now + 0.16
    elsif %w[w a s d i j k l].include?(key)
      key = nil
    end
    if now >= next_world
      key ||= client ? '?' : ' '
      next_world = now + 0.5
    end
    if key
      life = game.life
      if client
        result = client.update(key)
        game,status = result if result
      else
        game.step(key)
        status = game.message
      end
      window.bell if sound && (game.life < life || %w[x e c f].include?(key))
    end
    if now >= next_frame
      window.respond_to?(:render) ? window.render(game,status) : game.draw(window,status)
      next_frame = clock.call + 0.02
    end
  end
end

if File.basename($PROGRAM_NAME)=='redquest.rb'
  port = Integer(ENV.fetch('REDQUEST_PORT','4182'))
  if ARGV.first=='--join'
    client = Expedition.new(ARGV.fetch(1,'127.0.0.1'),port)
    play(client.update.first,client)
  else
    server = ARGV.first=='--server'
    seed = Integer(ARGV.fetch(server ? 1 : 0,'42'))
    path = File.join(Dir.home,".redquest-#{server ? 'coop-' : ''}#{seed}.json")
    game = File.exist?(path) ? RedQuest.load(path) : RedQuest.new(seed)
    if server
      host = ENV.fetch('REDQUEST_BIND','127.0.0.1')
      puts "RedQuest · #{host}:#{port}"
      Camp.new(game,path).run(TCPServer.new(host,port))
    else
      play(game)
      game.save(path)
    end
  end
end
