# frozen_string_literal: true
require 'json'

class RedQuest
  NAMES = %w[aire arcilla roca cobre cristal baliza basalto cangrejo viajero].freeze
  COLORS = [nil, [169,103,65], [132,137,140], [201,119,48],
            [59,235,222], [255,240,150], [54,43,69], [232,45,72], [68,135,255]].freeze
  SIZE = 64
  attr_reader :seed, :bag, :message, :lights, :pos, :selected

  def initialize(seed)
    @seed = seed
    @life,@food,@turn,@shells = 100,90,0,0
    @mobs = []
    @visitors = []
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

  def look(dx,dy)
    @yaw = (@yaw + dx) % (2*Math::PI)
    @pitch = (@pitch + dy).clamp(-1.53,1.53)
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

  attr_reader :life,:food,:turn,:shells,:mobs
  attr_accessor :visitors

  def surface(x,z)
    y = 31
    y -= 1 while cell(x,y,z).zero?
    y+1
  end

  def night?
    @turn%120 >= 80
  end

  def actors
    @mobs.map { |m| [m,7] } + @visitors.map { |p| [p,8] }
  end

  def step(key)
    return unless %w[w a s d i j k l x e c f 1 2 3 4 5].include?(key) || key==' '
    settle
    previous = @pos.dup
    hit = target
    if key=='f'
      if @shells>0
        @shells -= 1
        @food = [100,@food+40].min
        @life = [100,@life+20].min
        @message = 'Ración consumida.'
      else
        @message = 'Sin raciones. Caza cangrejos con X.'
      end
    elsif key=='x' && (mob=@mobs.find { |x,y,z| Math.hypot(x-@pos[0],z-@pos[2])<=2 && (y-@pos[1]).abs<=2 })
      @mobs.delete(mob)
      @shells += 1
      @message = 'Cangrejo capturado. F para comer.'
    elsif key=='e' && hit && actors.any? { |(x,y,z),_| [[x,y,z],[x,y+1,z]].include?(hit[2]) }
      @message = 'Espacio ocupado.'
    elsif key==' '
      @message = 'Esperas un turno.'
    else
      action(key)
    end
    return if 'ijklc12345'.include?(key)
    @life -= [previous[1]-@pos[1]-3,0].max*6
    @turn += 1
    @food = [0,@food-1].max if (@turn%3).zero?
    @life -= 2 if @food.zero?
    @life = [100,@life+1].min if @food>70 && @turn%4==0
    wildlife
    if @life<=0
      @pos = [32,[surface(32,32),30].min,32]
      @life,@food = 100,75
      @message = 'Volviste al campamento.'
    end
  end

  def wildlife
    x,y,z = @pos
    if @turn%12==1 && @mobs.size<6
      a = (x+(@turn%24==1 ? 5 : -5)).clamp(1,62)
      b = (z+(@turn%7)-3).clamp(1,62)
      p = [a,surface(a,b),b]
      @mobs << p if p[1]<30 && !@mobs.include?(p)
    end
    return unless night? || @turn.even?
    @mobs.each do |mob|
      a,h,b = mob
      next if @lights.any? { |u,_,v| Math.hypot(u-a,v-b)<4 }
      if Math.hypot(x-a,z-b)<=1.5 && (h-y).abs<=1
        @life -= night? ? 8 : 4
        @message = '¡Pinza! Pulsa X para cazar.'
        next
      end
      (x-a).abs > (z-b).abs ? a += (x<=>a) : b += (z<=>b)
      p = [a,surface(a,b),b]
      mob.replace(p) if p[1]<30 && !@mobs.include?(p)
    end
  end

  def state
    [2,@seed,@pos,@yaw,@pitch,@bag,@selected,@lights,@changes,
     @life,@food,@turn,@shells,@mobs]
  end

  def save(path)
    File.write(path+'.tmp',JSON.generate(state))
    File.rename(path+'.tmp',path)
  end

  def self.restore(data)
    version,seed,pos,yaw,pitch,bag,selected,lights,changes,*extra = data
    raise 'Guardado incompatible' unless [1,2].include?(version)
    game = new(seed)
    game.instance_eval do
      @pos,@yaw,@pitch,@bag,@selected,@lights = pos,yaw,pitch,bag,selected,lights
      @life,@food,@turn,@shells,@mobs = extra if version==2
      changes.each do |key,id|
        n = Integer(key)
        raise 'Bloque inválido' unless n.between?(4096,@cells.size-1) && (0..5).cover?(id)
        @changes[n] = @cells[n] = id
      end
      @message = 'Partida recuperada.'
    end
    game
  end

  def self.load(path)
    restore(JSON.parse(File.read(path)))
  end

  def pixels(scale=4)
    width,height = 800/scale,436/scale
    co,si = Math.cos(@yaw),Math.sin(@yaw)
    cp,sp = Math.cos(@pitch),Math.sin(@pitch)
    sky = night? ? [24,35,64] : [155,190,218]
    palette = {}
    overlay = {}
    actors.each do |(x,y,z),id|
      (id==8 ? [y,y+1] : [y]).each do |h|
        next unless cell(x,h,z)==0
        k = index(x,h,z)
        overlay[k] = 0
        @cells[k] = id
      end
    end
    Array.new(height) do |row|
      v = (height/2-row)*1.6/width
      f = cp-v*sp
      dy = sp+v*cp
      t = dy.clamp(0,1)
      horizon = night? ? 0x182340 : ((190-110*t).to_i<<16)|((215-65*t).to_i<<8)|(235-15*t).to_i
      line = []
      width.times do |col|
        u = (col-width/2)*1.6/width
        dx,dz = co*f-si*u,si*f+co*u
        hit = ray(dx,dy,dz)
        color = horizon
        if hit
          id,(x,y,z),_,distance,side = hit
          hash = (x*7+y*3+z)%5
          a = b = 0
          if distance < 22
            a = ((side==0 ? dz : dx)*distance*8+4).floor
            b = (side==1 ? dz*distance*8+4 : dy*distance*8+4.4).floor
            grain = (a*37+b*17+a*b*3+x+z)%13
            hash = (grain + (a/2+b/3)%4)%7
            hash = 8 if id==2 && (b%8==0 || (a+(b/8)*4)%8==0)
            hash = 1 if id==4 && (a+b)%5==0
          end
          if id==7 && distance < 13 && side!=1 && b%8==5 && [2,5].include?(a%8)
            line.concat([0x25162b]*scale)
            next
          end
          key = (((id*3+side)*9+hash)*32)+distance.to_i
          color = palette[key] ||= begin
            shade = [0.82,1.0,0.68][side]-hash*0.025
            shade *= 0.48 if night?
            shade = 1.0-hash*0.022 if [4,5,7,8].include?(id)
            fog = (distance/32)**2
            COLORS[id].zip(sky).reduce(0) { |rgb,(c,s)| (rgb<<8)|(c*shade*(1-fog)+s*fog).to_i }
          end
        end
        scale.times { line << color }
      end
      line
    end
  ensure
    overlay.each_key { |k| @cells[k]=0 }
  end

  def draw(w,status=@message)
    scale = ENV.fetch('REDQUEST_SCALE','2').to_i
    scale = 2 unless [1,2,4].include?(scale)
    w.present(pixels(scale),scale) do
      w.box(0,0,800,29,0x211c29)
      w.label(14,19,"REDQUEST    #{@pos.join(' / ')}    #{night? ? 'NOCHE' : 'DIA'}  #{@turn/120+1}    BALIZAS #{@lights.size}/3   RACIONES #{@shells}")
      w.label(535,19,'VIDA')
      w.box(570,9,@life,10,0xf45455)
      w.label(680,19,'H')
      w.box(694,9,@food,10,0xf9c258)
      w.box(393,217,15,2,0xffffff)
      w.box(399,211,2,15,0xffffff)
      w.box(0,436,800,64,0x211c29)
      (1..5).each do |i|
        x = (i-1)*157+9
        w.box(x,442,150,25,i==@selected ? 0x844233 : 0x393340)
        w.box(x+6,448,13,13,COLORS[i].reduce(0){|a,b| a*256+b})
        w.label(x+25,459,"#{i}  #{NAMES[i]}  #{@bag[i]}")
      end
      w.label(12,487,status)
      w.label(505,487,'X picar  E poner  C crear  F comer  Q salir',0xeabe85)
    end
  end
end

require_relative 'play' if $PROGRAM_NAME==__FILE__
