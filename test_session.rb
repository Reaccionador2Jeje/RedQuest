require_relative 'redquest'
load File.join(__dir__,'test_mruby.rb')
s=QuestSession.new
raise unless s.dirty.size==16 && s.dirty.empty?
s.game.edit([32,7,32],3)
raise unless s.dirty.sort==[5,6,9,10]
raise if s.game.edit([-1,5,0],1)
raise if s.game.edit([0,0,0],1)
before=s.game.state
begin
  QuestSession.load('invalid')
  raise 'accepted corrupted save'
rescue ArgumentError
rescue RuntimeError=>e
  raise unless e.message=='Invalid save'
end
raise unless before==s.game.state
puts 'OK dirty chunks, bounds and saves'
