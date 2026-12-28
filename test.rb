require_relative 'redquest'
require 'tmpdir'

def check(condition)
  raise caller.first unless condition
end

[0,42,-123,900].each do |seed|
  game = RedQuest.new(seed)
  check(game.pixels.size == 109)
  check(game.cell(0,0,1) == 6)
  check(game.cell(-1,12,20) == 6)
  game.action('c')
  check(game.bag[5].zero?)
  'xjxllxjc'.each_char { |key| game.action(key) }
  check(game.bag == [0,10,0,0,0,1])
  game.action('e')
  check(game.lights.size == 1)
  game.bag[5] = 2
  game.action('e')
  check(game.lights.size == 1 && game.bag[5] == 2)
  [22,46].each do |x|
    game.pos.replace([x,6,32])
    (x..x+3).each { |a| (6..8).each { |y| game.edit([a,y,32],0) } }
    game.edit([x+3,6,32],2)
    game.action('e')
  end
  check(game.lights.size == 3)
  Dir.mktmpdir do |dir|
    file = File.join(dir,'world')
    game.save(file)
    copy = RedQuest.load(file)
    check(copy.lights == game.lights && copy.pos == game.pos && copy.bag == game.bag)
    check(copy.target == game.target)
    copy.action('x')
    check(copy.lights.size == 2)
  end
  game = RedQuest.new(seed)
  game.action('w')
  check(game.pos == [33,6,32])
  game.edit([34,6,32],2)
  game.edit([34,7,32],2)
  game.action('w')
  check(game.pos == [33,6,32])
  game.edit([34,7,32],0)
  game.action('w')
  check(game.pos == [34,7,32])
  game.action('s')
  check(game.pos == [33,6,32])
end
puts 'OK · 4 mundos'

require_relative 'play'
game = RedQuest.new(42)
legacy = game.state.first(9)
legacy[0] = 1
check(RedQuest.restore(legacy).life==100)
game.step(' ')
check(!game.mobs.empty?)
game.mobs.replace([[33,6,32]])
game.step(' ')
check(game.life<100)
game.step('x')
check(game.shells==1)
game.step('f')
check(game.shells.zero? && game.food==100)
game.pixels
check(game.target.first==4)
Dir.mktmpdir do |dir|
  server = TCPServer.new('127.0.0.1',0)
  port = server.addr[1]
  path = File.join(dir,'coop')
  camp = Camp.new(RedQuest.new(42),path)
  worker = Thread.new { camp.run(server) }
  begin
    a,b = Array.new(2) { Expedition.new('127.0.0.1',port) }
    a.update
    b.update
    a.update('x')
    check(b.update.first.bag[4]==1)
    a.update('w')
    other = b.update.first
    check(other.pos==[32,6,32] && other.visitors==[[33,6,32]])
    check(RedQuest.load(path).bag[4]==1)
  ensure
    worker.kill.join
    server.close
  end
end
puts 'OK · supervivencia, migración y dos clientes TCP'
