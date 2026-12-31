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
  window = Window.new
  sound = true
  status = game.message
  dirty = true
  loop do
    game.draw(window,status) if dirty
    dirty = false
    key = window.event(client ? 0.3 : nil)
    break if key=='q'
    if key==:refresh
      dirty = true
      next
    end
    if key=='m'
      sound = !sound
      status = sound ? 'Sonido activo' : 'Silencio'
      dirty = true
      next
    end
    life = game.life
    if client
      result = client.update(key || '?')
      next unless result
      game,status = result
    elsif key
      game.step(key)
      status = game.message
    else
      next
    end
    window.bell if sound && (game.life<life || %w[x e c f].include?(key))
    dirty = true
  end
end

if File.basename($PROGRAM_NAME)=='redquest.rb'
  software = ARGV.delete('--software')
  port = Integer(ENV.fetch('REDQUEST_PORT','4182'))
  if ARGV.first=='--online'
    require_relative 'lib/online_view'
    require_relative 'lib/desktop'
    require_relative 'online/client'
    host=ARGV.fetch(1,'127.0.0.1')
    name=ARGV.fetch(2) { abort 'Uso: ruby redquest.rb --online HOST NOMBRE CLASE' }
    role=ARGV.fetch(3,'explorer')
    client=RedQuestOnline::Client.new(host,Integer(ENV.fetch('REDQUEST_ONLINE_PORT','4190')),name,role)
    DesktopQuest.new(RedQuest.new(42),nil,online:client).run
  elsif ARGV.first=='--join'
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
      if software
        play(game)
        game.save(path)
      else
        require_relative 'lib/desktop'
        QuestSession.enrich(game) unless File.exist?(path)
        DesktopQuest.new(game,path).run
      end
    end
  end
end

