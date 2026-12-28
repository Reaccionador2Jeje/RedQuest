require_relative 'redquest'
require 'tmpdir'

def check(condition)
  raise caller.first unless condition
end

[0,42,-123,900].each do |seed|
  game = RedQuest.new(seed)
  check(game.frame(73,11).lines.size == 15)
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
