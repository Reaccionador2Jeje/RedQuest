require 'tmpdir'
require 'timeout'
require_relative 'online/server'
require_relative 'lib/online_view'

def check(c,msg='assertion failed')
  raise msg unless c
end

Dir.mktmpdir do |dir|
  time=100.0
  path=File.join(dir,'realm.json')
  realm=RedQuestOnline::Realm.new(path,clock: -> {time})
  a,token=realm.login('Cris','guardian',nil)
  b,other=realm.login('Adel','explorer',nil)
  check(token.size==64 && other!=token)
  begin
    realm.login('Cris','guardian',token)
    raise 'duplicate login accepted'
  rescue RuntimeError=>e
    check(e.message.include?('conectado'))
  end
  ca=[nil,nil];cb=[nil,nil]
  initial=realm.request(a,{'op'=>'poll'},ca)
  check(initial['terrain'].size==131072 && initial['online']==2 && initial['hp_max']==125)
  check(initial['players']==['Adel'])
  replica=QuestSession.new
  replica.online_apply(initial['state'],initial['terrain'],initial['edits'],initial['status'])
  check(replica.game.pos==realm.players[a]['pos'])
  realm.request(b,{'op'=>'poll'},cb)
  # Stay at original spawn and mine one visible crystal/copper block.
  before=realm.players[a]['bag'].dup
  mined=realm.request(a,{'op'=>'tick','action'=>'x'},ca)
  check(!mined['edits'].empty? && realm.players[a]['bag'].sum==before.sum+1,'mine did not edit terrain')
  delta=realm.request(b,{'op'=>'poll'},cb)
  check(delta['edits']==mined['edits'] && delta['terrain'].empty?,'shared delta')
  replica.online_apply(mined['state'],mined['terrain'],mined['edits'],mined['status'])
  index,id=mined['edits'].split(',').map(&:to_i)
  check(replica.game.cell(index%64,index/4096,index/64%64)==id)
  check(realm.players[b]['bag']==before,'inventories leaked across players')
  # Forged position ignored, and movement can't be spammed.
  time+=1
  old=realm.players[a]['pos'].dup
  realm.request(a,{'op'=>'tick','f'=>1,'pos'=>[60,30,60]},ca)
  moved=realm.players[a]['pos'].dup
  check((moved[0]-old[0]).abs<=1 && (moved[2]-old[2]).abs<=1)
  realm.request(a,{'op'=>'tick','f'=>1},ca)
  check(realm.players[a]['pos']==moved)
  time+=1
  realm.players[a]['progress']['miner']=5
  xp=realm.players[a]['xp']
  realm.request(a,{'op'=>'tick','action'=>'r'},ca)
  check(realm.players[a]['xp']==xp+35)
  time+=1
  realm.request(a,{'op'=>'tick','action'=>'r'},ca)
  check(realm.players[a]['xp']==xp+35,'duplicate reward')
  time+=1
  realm.request(a,{'op'=>'guild_create','name'=>'AtDev'},ca)
  time+=1
  check(realm.request(b,{'op'=>'guild_join','name'=>'AtDev'},cb)['guild']=='AtDev')
  time+=1
  realm.request(a,{'op'=>'tick','action'=>'b'},ca)
  check(realm.players[a]['shells']==3)
  time+=1
  gold=realm.players[a]['gold']
  listing=realm.request(a,{'op'=>'market_list','item'=>1,'qty'=>2,'price'=>4},ca)['market'].first
  check(listing && realm.players[a]['bag'][1]==8,'escrow')
  time+=1
  realm.request(b,{'op'=>'market_buy','id'=>listing['id']},cb)
  check(realm.players[b]['bag'][1]==12 && realm.players[a]['gold']==gold+4)
  time+=1
  realm.request(b,{'op'=>'market_buy','id'=>listing['id']},cb)
  check(realm.players[b]['bag'][1]==12,'double purchase')
  time+=1
  result=realm.request(a,{'op'=>'tick','action'=>'p'},ca)
  check(result['zone']==1 && result['terrain'].size==131072 && result['players'].empty?)
  check(realm.players[b]['zone']==0)
  time+=1
  realm.logout(a);realm.logout(b)
  copy=RedQuestOnline::Realm.new(path,clock: -> {time})
  begin
    copy.login('Cris','guardian','wrong')
    raise 'wrong credential accepted'
  rescue RuntimeError=>e
    check(e.message.include?('Credencial'))
  end
  id,issued=copy.login('Cris','guardian',token)
  check(issued.nil? && copy.players[id]['zone']==1 && copy.players[id]['guild']=='atdev')
  copy.logout(id)
  puts 'OK: auth, terrain sync, inventory, movement limits, quests, guild, economy, travel, persistence'
end

# Real TCP: 32 concurrent sessions, shared player presence, bounded protocol.
Dir.mktmpdir do |dir|
  realm=RedQuestOnline::Realm.new(File.join(dir,'realm.json'))
  server=RedQuestOnline::Server.new(realm,'127.0.0.1',0)
  worker=Thread.new { server.run }
  sockets=[]
  begin
    Timeout.timeout(40) do
      32.times do |i|
        s=TCPSocket.new('127.0.0.1',server.port)
        sockets<<s
        s.puts(JSON.generate({'op'=>'login','version'=>3,'name'=>"Player_#{i}",'role'=>'explorer'}))
        r=JSON.parse(s.gets)
        check(r['ok'] && r['online']==i+1)
      end
      threads=sockets.map do |s|
        Thread.new do
          3.times do
            s.puts('{"op":"poll"}')
            r=JSON.parse(s.gets)
            check(r['online']==32 && r['players'].size==31 && r['terrain'].empty?)
          end
        end
      end
      threads.each(&:value)
      extra=TCPSocket.new('127.0.0.1',server.port)
      check(extra.gets.nil?,'cap not enforced')
      extra.close
    end
    puts 'OK: 32 simultaneous TCP clients, 96 sync requests and 33rd connection rejected'
  ensure
    sockets.each { |s| s.close rescue nil }
    server.stop
    worker.join(10)
  end
end
