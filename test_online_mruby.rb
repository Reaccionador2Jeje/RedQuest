s=QuestSession.new
state=[[32,6,32],[0,-0.32],[0,10,0,0,0,0],[1,125,90,0,2],[],[[33,6,32]].flatten,[[34,6,32]].flatten].map { |row| row.join(',') }.join("\n")
terrain=('6'*4096)+('0'*(131072-4096))
s.online_apply(state,terrain,'','Server online')
raise 'wrong frame' unless s.frame[6]==125 && s.status=='Server online'
s.online_apply(state,'','4096,2','Delta')
raise 'block did not sync' unless s.game.cell(0,1,0)==2
raise 'actor sync' unless s.actors.size>0
s.online_camera(0.1)
puts 'OK: mruby online snapshot, terrain, deltas, actors'
