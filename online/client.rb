require 'socket'
require 'json'
require 'thread'
require 'fileutils'
require 'timeout'

module RedQuestOnline
  # Used by graphical desktop and the terminal client. Rendering never waits on TCP.
  class Client
    attr_reader :error
    def initialize(host,port,name,role,auth_file=File.join(Dir.home,'.redquest-online.json'))
      @host,@port,@name,@role,@auth_file=host,port,name,role,auth_file
      @lock=Mutex.new;@input=[0.0,0.0,0.0,0.0];@actions=[];@snapshots=SizedQueue.new(16)
      @closed=false
      @thread=Thread.new { network }
    end
    def input(f,s,dx,dy)
      @lock.synchronize { @input[0]=f;@input[1]=s;@input[2]+=dx;@input[3]+=dy }
    end
    def action(key)
      @lock.synchronize { @actions << {'op'=>'tick','action'=>key} if @actions.size<24 }
    end
    def command(cmd)
      @lock.synchronize { @actions << cmd if @actions.size<24 }
    end
    def guild(op,name)
      @lock.synchronize { @actions << {'op'=>op,'name'=>name} if @actions.size<24 }
    end
    def drain
      result=[]
      loop { result << @snapshots.pop(true) }
    rescue ThreadError
      result
    end
    def auth
      File.file?(@auth_file) ? JSON.parse(File.read(@auth_file)) : {}
    end
    def exchange(cmd)
      @socket.puts(JSON.generate(cmd))
      line=Timeout.timeout(10) { @socket.gets(400_000) }
      raise 'Servidor desconectado' unless line && line.end_with?("\n")
      r=JSON.parse(line);raise r.fetch('error','Error del servidor') unless r['ok']
      r
    end
    def network
      key="#{@host}:#{@port}/#{@name.downcase}"
      tokens=auth
      @socket=Socket.tcp(@host,@port,connect_timeout:5)
      first=exchange({'op'=>'login','version'=>3,'name'=>@name,'role'=>@role,'token'=>tokens[key]})
      if first['token']
        tokens[key]=first['token']
        File.open(@auth_file+'.tmp','w',0600) { |f| f.write(JSON.generate(tokens)) }
        File.rename(@auth_file+'.tmp',@auth_file)
      end
      @snapshots.push(first)
      until @closed
        cmd=@lock.synchronize do
          f,s,dx,dy=@input;@input[2]=@input[3]=0.0
          extra=@actions.shift || {}
          extra['op'] && extra['op']!='tick' ? extra : {'op'=>'tick','f'=>f,'s'=>s,'dx'=>dx,'dy'=>dy}.merge(extra)
        end
        @snapshots.push(exchange(cmd))
        sleep(0.19)
      end
    rescue StandardError=>e
      @error=e.message unless @closed
    ensure
      @socket&.close rescue nil
    end
    def close
      @closed=true;@socket&.close rescue nil
      @thread&.kill
      @thread&.join
    end
  end
end
