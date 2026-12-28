# frozen_string_literal: true
require 'json'
require 'io/console'

class RedQuest
  NAMES = %w[aire arcilla roca cobre cristal baliza basalto].freeze
  COLORS = [nil, [215,106,65], [118,113,131], [255,170,52],
            [59,235,222], [255,240,150], [54,43,69]].freeze
  SIZE = 64
  attr_reader :seed, :bag, :message, :lights, :pos, :selected

  def initialize(seed)
    @seed = seed
    @cells = Array.new(64*64*32, 0)
    @changes = {}
    @bag = [0, 10, 0, 0, 0, 0]
    @selected = 1
    @lights = []
    @yaw = 0.0
    @pitch = -0.32
    @pos = [32, 6, 32]
    @message = 'Enciende 3 balizas separadas por 8 bloques.'
    rng = Random.new(seed)
    phase = rng.rand * 6
    SIZE.times do |z|
      SIZE.times do |x|
        radius = Math.hypot(x-32, z-32)
        h = 6 + (Math.sin(x*0.29+phase)*2 + Math.cos(z*0.22)*2 + radius/8).round
        h = 6 if radius < 7
        h.times do |y|
          ore = rng.rand(100)
          id = if y.zero? then 6
               elsif y == h-1 then 1
               elsif ore < 12 then 3
               elsif ore < 17 then 4
               else 2
               end
          @cells[index(x,y,z)] = id
        end
        if radius > 5 && rng.rand < 0.055
          rng.rand(1..3).times { |i| @cells[index(x,h+i,z)] = 4 }
        end
      end
    end
    [3,4,3].each_with_index { |id,i| @cells[index(35,6,31+i)] = id }
  end

  def index(x,y,z)
    x + (z << 6) + (y << 12)
  end

  def cell(x,y,z)
    return 6 unless x.between?(0,63) && z.between?(0,63) && y >= 0
    return 0 if y >= 32
    @cells[index(x,y,z)]
  end

  def edit(point,id)
    key = index(*point)
    @changes[key] = @cells[key] = id
  end

  # DDA: cross exactly one voxel boundary per iteration.
  def ray(dx,dy,dz,limit=26)
    x,y,z = @pos
    y += 1
    sx,sy,sz = [dx,dy,dz].map { |v| v.negative? ? -1 : 1 }
    ax,ay,az = [dx,dy,dz].map { |v| 1.0/v.abs }
    tx,ty,tz = ax*0.5, dy.negative? ? ay*0.55 : ay*0.45, az*0.5
    loop do
      if tx <= ty && tx <= tz
        distance = tx
        tx += ax
        x += sx
        side = 0
      elsif ty <= tz
        distance = ty
        ty += ay
        y += sy
        side = 1
      else
        distance = tz
        tz += az
        z += sz
        side = 2
      end
      return if distance > limit || y >= 32
      id = cell(x,y,z)
      next if id.zero?
      point = [x,y,z]
      before = point.dup
      before[side] -= [sx,sy,sz][side]
      return [id,point,before,distance,side]
    end
  end

  def target
    ray(Math.cos(@yaw)*Math.cos(@pitch),Math.sin(@pitch),Math.sin(@yaw)*Math.cos(@pitch),5)
  end

  def settle
    @pos[1] -= 1 while cell(@pos[0],@pos[1]-1,@pos[2]).zero?
  end

  def move(angle)
    x,y,z = @pos
    dx,dz = Math.cos(angle).round, Math.sin(angle).round
    y += 1 unless cell(x+dx,y,z+dz).zero?
    return 'Techo bajo.' if y > 29 || !cell(x,y+1,z).zero?
    [[dx,dz],[dx,0],[0,dz]].each do |a,b|
      return 'Paso bloqueado.' unless (y..y+1).all? { |h| cell(x+a,h,z+b).zero? }
    end
    @pos = [x+dx,y,z+dz]
    settle
    ''
  end

  def interact(mine)
    hit = target
    return 'Acércate al bloque.' unless hit
    id,point,before = hit
    if mine
      return 'Basalto irrompible.' if id == 6
      edit(point,0)
      @lights.delete(point)
      @bag[id] += 1
      settle
      return "+1 #{NAMES[id]}"
    end
    return 'Sin existencias.' if @bag[@selected].zero?
    x,y,z = before
    return 'Estás ahí.' if x == @pos[0] && z == @pos[2] && (y-@pos[1]).between?(0,1)
    if @selected == 5
      return 'Demasiado cerca de otra baliza.' if @lights.any? { |a,_,b| Math.hypot(x-a,z-b) < 8 }
      @lights << before
    end
    edit(before,@selected)
    @bag[@selected] -= 1
    @lights.size >= 3 ? '¡Red completa! Puedes seguir construyendo.' : 'Colocado.'
  end

  def action(key)
    @message = case key
    when 'w','s','a','d'
      move(@yaw + {'w'=>0,'s'=>Math::PI,'a'=>-Math::PI/2,'d'=>Math::PI/2}[key])
    when 'j','l'
      @yaw += (key == 'j' ? -1 : 1)*Math::PI/12
      ''
    when 'i','k'
      @pitch = (@pitch + (key == 'i' ? 0.16 : -0.16)).clamp(-1.53,1.53)
      ''
    when '1'..'5'
      @selected = key.to_i
      NAMES[@selected]
    when 'x','e' then interact(key == 'x')
    when 'c'
      if @bag[3] >= 2 && @bag[4] >= 1
        @bag[3] -= 2
        @bag[4] -= 1
        @bag[5] += 1
        @selected = 5
        'Baliza lista. Usa E para instalarla.'
      else
        'Necesitas 2 de cobre y 1 cristal.'
      end
    else 'WASD mover  IJKL mirar  X extraer  E poner  C fabricar'
    end
  end

  def save(path)
    data = [1,@seed,@pos,@yaw,@pitch,@bag,@selected,@lights,@changes]
    File.write(path+'.tmp',JSON.generate(data))
    File.rename(path+'.tmp',path)
  end

  def self.load(path)
    version,seed,pos,yaw,pitch,bag,selected,lights,changes = JSON.parse(File.read(path))
    raise 'Guardado incompatible' unless version == 1
    game = new(seed)
    game.instance_eval do
      @pos,@yaw,@pitch,@bag,@selected,@lights = pos,yaw,pitch,bag,selected,lights
      changes.each do |key,id|
        n = Integer(key)
        raise 'Bloque inválido' unless n.between?(4096,@cells.size-1) && (0..5).cover?(id)
        @changes[n] = @cells[n] = id
      end
      @message = 'Partida recuperada.'
    end
    game
  end

  def pixel(hit,v)
    unless hit
      t = (v*100).to_i.clamp(0,100)
      return "#{251-t};#{185-t/3};#{135+t}"
    end
    id,(x,y,z),_,distance,side = hit
    shade = [0.80,1.0,0.66][side] - ((x*7+y*3+z)%5)*0.025
    shade = 1 if id >= 4 && id <= 5
    fog = (distance/30)**2
    COLORS[id].zip([249,174,145]).map { |c,f| (c*shade*(1-fog)+f*fog).to_i }.join(';')
  end

  def frame(width,height)
    co,si = Math.cos(@yaw),Math.sin(@yaw)
    cp,sp = Math.cos(@pitch),Math.sin(@pitch)
    lines = [" REDQUEST  /  #{@seed}   XYZ #{@pos.join(' ')}   Balizas #{@lights.size}/3"]
    height.times do |row|
      line = +''
      width.times do |col|
        u = (col-width/2)*1.6/width
        colors = [0,1].map do |half|
          v = (height/2*2-row*2-half)*1.6/width
          f = cp-v*sp
          dy = sp+v*cp
          pixel(ray(co*f-si*u,dy,si*f+co*u),dy)
        end
        if row == height/2 && col == width/2
          line << "\e[97;40m+"
        else
          line << "\e[38;2;#{colors.first};48;2;#{colors.last}m▀"
        end
      end
      lines << line + "\e[0m"
    end
    lines << (1..5).map { |i| "#{i == @selected ? '>' : ' '}#{i} #{NAMES[i]} #{@bag[i]}" }.join
    lines << " Mira #{NAMES[target&.first || 0]}  |  #{@message}"
    lines << ' WASD mover  IJKL mirar  X picar  E poner  C fabricar  Q guardar/salir'
    lines.join("\e[K\n") + "\e[K"
  end
end

if $PROGRAM_NAME == __FILE__
  abort 'Abre una terminal interactiva.' unless STDIN.tty? && STDOUT.tty?
  seed = Integer(ARGV.fetch(0,'42'))
  path = File.join(Dir.home,".redquest-#{seed}.json")
  game = File.exist?(path) ? RedQuest.load(path) : RedQuest.new(seed)
  begin
    print "\e[?1049h\e[?25l"
    loop do
      rows,cols = STDOUT.winsize
      if rows < 15 || cols < 74
        print "\e[H\e[2JAmplía a 74x15. Q para salir."
      else
        print "\e[H", game.frame([cols-2,94].min | 1, [rows-6,30].min | 1), "\e[J"
      end
      STDOUT.flush
      key = STDIN.getch.downcase
      break if ["\u0003",'q'].include?(key)
      game.action(key)
    end
  ensure
    print "\e[0m\e[?25h\e[?1049l"
    game.save(path)
  end
end
