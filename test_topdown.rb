require 'tmpdir'
require_relative 'online/realm'
require_relative 'lib/online_view'
require_relative 'lib/topdown'

def assert2(c,m)
  raise m unless c
end
Dir.mktmpdir do |dir|
  now=10.0
  realm=RedQuestOnline::Realm.new(File.join(dir,'realm.json'),clock: -> {now})
  id,_=realm.login('MapTester','explorer',nil)
  p=realm.players[id]
  z=realm.zones[0];w=z.world
  # Controlled flat patch for cardinal movement and adjacent block selection.
  (35..40).each do |x|
    (34..38).each do |b|
      (1..31).each { |y| w.edit([x,y,b],y<=5 ? 2 : 0) }
    end
  end
  p['pos']=[36,6,36];cursor=[nil,nil]
  send_tick=lambda do |extra|
    now+=0.5
    realm.request(id,{'op'=>'tick','topdown'=>true}.merge(extra),cursor)
  end
  first=send_tick.call('f'=>1)
  assert2(p['pos']==[36,6,35],'north not absolute')
  assert2(first['terrain'].size==131072,'map missing')
  second=send_tick.call('s'=>1)
  assert2(p['pos']==[37,6,35],'east not absolute')
  before=p['bag'][2]
  mined=send_tick.call('action'=>'x','pos'=>[60,30,60])
  assert2(p['bag'][2]==before+1 && w.cell(38,5,35)==0,'adjacent mining failed')
  assert2(!mined['edits'].empty? && p['pos']==[37,6,35],'mining moved player or failed delta')
  placed=send_tick.call('action'=>'e')
  assert2(w.cell(38,5,35)==1 && !placed['edits'].empty?,'adjacent building failed')
  # Aim north without moving; old protocol still retains yaw-relative control.
  before_pos=p['pos'].dup
  send_tick.call('dx'=>0,'dy'=>1)
  assert2(p['pos']==before_pos && Math.sin(p['yaw'])< -0.99,'2D facing failed')
  replica=QuestSession.new
  replica.online_apply(first['state'],first['terrain'],first['edits'],first['status'])
  replica.online_apply(second['state'],second['terrain'],second['edits'],second['status'])
  replica.online_apply(mined['state'],mined['terrain'],mined['edits'],mined['status'])
  replica.online_apply(placed['state'],placed['terrain'],placed['edits'],placed['status'])
  chunk=replica.top_mesh(10)
  assert2(chunk.size>0 && chunk.size%36==0,'2D geometry invalid')
  assert2(chunk.each_slice(6).all? { |v| v[2]==0.0 && v[3..5].all? { |c| c.between?(0,1) } },'nonplanar or invalid color')
  assert2(replica.top_actors.size>0,'player sprite missing')
  puts 'OK: absolute map movement, facing, adjacent mining/building, server deltas and planar 2D sprite geometry'
end
