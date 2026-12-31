require 'socket'
require_relative 'realm'

module RedQuestOnline
  class Server
    MAX_CLIENTS=32
    MAX_REQUEST=4096
    attr_reader :port
    def initialize(realm,host='127.0.0.1',port=4190)
      @realm=realm;@listener=TCPServer.new(host,port);@port=@listener.addr[1]
      @clients={};@lock=Mutex.new;@running=true
    end
    def read(socket)
      # A deadline also limits slow partial-line clients.
      line=+''
      deadline=Process.clock_gettime(Process::CLOCK_MONOTONIC)+15
      loop do
        remaining=deadline-Process.clock_gettime(Process::CLOCK_MONOTONIC)
        raise IOError,'Tiempo de espera agotado' if remaining<=0 || !IO.select([socket],nil,nil,remaining)
        char=socket.read(1)
        return nil unless char
        break if char=="\n"
        line<<char
        raise IOError,'Solicitud demasiado grande' if line.bytesize>MAX_REQUEST
      end
      data=JSON.parse(line)
      raise 'Solicitud inválida' unless data.is_a?(Hash)
      data
    end
    def write(socket,data)
      socket.puts(JSON.generate(data))
    end
    def handle(socket)
      id=nil
      hello=read(socket)
      return unless hello && hello['op']=='login' && hello['version']==PROTOCOL
      id,token=@realm.login(hello['name'],hello['role'],hello['token'])
      cursor=[nil,nil]
      response=@realm.request(id,{'op'=>'poll'},cursor)
      response['token']=token if token
      write(socket,response)
      last=0.0
      while (cmd=read(socket))
        now=Process.clock_gettime(Process::CLOCK_MONOTONIC)
        sleep(0.07-(now-last)) if now-last<0.07
        last=Process.clock_gettime(Process::CLOCK_MONOTONIC)
        write(socket,@realm.request(id,cmd,cursor))
      end
    rescue IOError,SystemCallError
    rescue StandardError => e
      begin
        write(socket,{'ok'=>false,'error'=>e.message[0,150]})
      rescue IOError,SystemCallError
      end
    ensure
      @realm.logout(id) if id
      socket.close rescue nil
      @lock.synchronize { @clients.delete(socket) }
    end
    def run
      ticker=Thread.new { while @running;@realm.tick;sleep(0.12);end }
      while @running
        socket=@listener.accept
        @lock.synchronize do
          if @clients.size>=MAX_CLIENTS
            socket.close
          else
            @clients[socket]=Thread.new(socket) { |s| handle(s) }
          end
        end
      end
    rescue IOError,Errno::EBADF
      raise if @running
    ensure
      @running=false
      ticker&.join
      @realm.save
    end
    def stop
      @running=false;@listener.close rescue nil
      clients=@lock.synchronize { @clients.to_a }
      clients.each { |sock,_| sock.close rescue nil }
      clients.each { |_,thread| thread.join(2) }
    end
  end
end

if $PROGRAM_NAME==__FILE__
  realm=RedQuestOnline::Realm.new(ENV.fetch('REDQUEST_REALM','realm.json'))
  server=RedQuestOnline::Server.new(realm,ENV.fetch('REDQUEST_BIND','127.0.0.1'),Integer(ENV.fetch('REDQUEST_PORT','4190')))
  puts "RedQuest Online v0.3 · #{server.port} · LAN privada · 32 plazas"
  trap('INT') { Thread.new { server.stop } }
  trap('TERM') { Thread.new { server.stop } }
  server.run
end
