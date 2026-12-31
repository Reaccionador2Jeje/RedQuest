s=QuestSession.new
raise 'bad frame' unless s.frame.size==16
raise 'empty terrain' unless s.mesh(10).size>0
raise 'invalid mesh' unless s.mesh(10).size%18==0
s.action('x')
copy=QuestSession.load(s.dump)
raise 'save mismatch' unless copy.game.state==s.game.state
s.update(0.1,1,0,0,0)
s.update(0.1,1,0,0,0)
raise 'movement' unless s.game.pos[0]>32
puts 'OK shared mruby core'
