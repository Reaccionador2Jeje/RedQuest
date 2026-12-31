# Shared game loop and terrain mesher. No OS, GL or file dependencies.
class RedQuest
  attr_reader :yaw, :pitch

  def look(dx,dy)
    @yaw = (@yaw + dx) % (Math::PI*2)
    @pitch = (@pitch + dy).clamp(-1.48,1.48)
  end

  # Enemies choose a traversable neighbouring square, not a teleport up cliffs.
  def wildlife
    x,y,z = @pos
    if @turn%12==1 && @mobs.size<8
      a = (x+(@turn%24==1 ? 5 : -5)).clamp(1,62)
      b = (z+(@turn%7)-3).clamp(1,62)
      p = [a,surface(a,b),b]
      @mobs << p if p[1]<30 && !@mobs.include?(p)
    end
    return unless night? || (@turn%2).zero?
    @mobs.each do |mob|
      a,h,b = mob
      next if @lights.any? { |u,_,v| RedQuest.hypot(u-a,v-b)<4 }
      if RedQuest.hypot(x-a,z-b)<=1.5 && (h-y).abs<=1
        @life -= night? ? 8 : 4
        @message = '¡Pinza! Pulsa X para cazar.'
        next
      end
      candidates = []
      [[1,0],[-1,0],[0,1],[0,-1]].each do |dx,dz|
        u,v = a+dx,b+dz
        next unless u.between?(1,62) && v.between?(1,62)
        p = [u,surface(u,v),v]
        next if (p[1]-h).abs>1 || p[1]>=30 || @mobs.include?(p) || p==@pos
        candidates << p
      end
      goal = candidates.min_by { |u,k,v| (u-x)**2+(v-z)**2+(k-y)**2 }
      mob.replace(goal) if goal
    end
  end
end

class QuestSession
  # xyz + rgb, counterclockwise triangles. Each exposed face only.
  FACES = [
    [-1,0,0,0.76, [[0,0,0],[0,0,1],[0,1,1],[0,1,0]]],
    [1,0,0,0.85, [[1,0,1],[1,0,0],[1,1,0],[1,1,1]]],
    [0,-1,0,0.50, [[0,0,1],[0,0,0],[1,0,0],[1,0,1]]],
    [0,1,0,1.00, [[0,1,0],[0,1,1],[1,1,1],[1,1,0]]],
    [0,0,-1,0.65, [[1,0,0],[0,0,0],[0,1,0],[1,1,0]]],
    [0,0,1,0.90, [[0,0,1],[1,0,1],[1,1,1],[0,1,1]]]
  ]
  TRI = [0,1,2,0,2,3]
  attr_reader :game
  def self.enrich(game)
    # Landmarks are normal editable blocks, persisted as world changes.
    [[12,14],[50,16],[48,50]].each_with_index do |(x,z),i|
      y=game.surface(x,z)
      next unless y.between?(2,26)
      (-2..2).each do |a|
        (-2..2).each do |b|
          game.edit([x+a,y,z+b],2) if game.cell(x+a,y,z+b)==0
        end
      end
      [-2,2].each do |a|
        [-2,2].each do |b|
          (1..3).each { |h| game.edit([x+a,y+h,z+b], h==3 ? 4 : 2) if game.cell(x+a,y+h,z+b)==0 }
        end
      end
      game.edit([x,y+1,z],i==1 ? 3 : 4) if game.cell(x,y+1,z)==0
    end
    game
  end

  def initialize(game=nil)
    game ||= self.class.enrich(RedQuest.new(42))
    @game = game
    @dirty = (0...16).to_a
    @time = 0.0
    @idle = 0.0
    @camera = game.pos.map(&:to_f)
  end

  def update(dt, forward, strafe, dx, dy)
    dt = dt.to_f.clamp(0.0,0.1)
    @game.look(dx,dy)
    @time += dt
    @idle += dt
    if (forward.abs>0.25 || strafe.abs>0.25) && @time>=0.18
      @game.step(forward.abs>=strafe.abs ? (forward>0 ? 'w' : 's') : (strafe>0 ? 'd' : 'a'))
      @time = @idle = 0.0
    elsif @idle>=1.0
      @game.step(' ')
      @idle = 0.0
    end
    p = @game.pos
    3.times do |i|
      @camera[i] = (p[i]-@camera[i]).abs>4 ? p[i].to_f : @camera[i]+(p[i]-@camera[i])*[dt*14,1.0].min
    end
  end

  def action(key)
    @game.step(key)
  end

  def dirty
    ids = (@dirty + @game.dirty_chunks).uniq
    @dirty = []
    ids
  end

  def face(out,x,y,z,id,f,scale=1.0)
    rgb = RedQuest::COLORS[id]
    shade = f[3] * (0.90 + ((x*13+y*7+z*19)%7)*0.019)
    shade = 1.0 if id==4 || id==5
    # Contrasting topsoil, mineral veins and bas-relief through vertex shading.
    r,g,b = rgb.map { |c| c*shade/255.0 }
    if id==1
      # Warm dunes in the east; cool highlands in the west.
      r *= x>43 ? 1.07 : 0.94
      b *= x<20 ? 1.17 : 0.92
    end
    TRI.each do |i|
      a,h,c = f[4][i]
      out.concat([x+a*scale,y+h*scale,z+c*scale,r,g,b])
    end
  end

  def mesh(chunk)
    out = []
    sx,sz = (chunk%4)*16,(chunk/4)*16
    (sz...sz+16).each do |z|
      (sx...sx+16).each do |x|
        (1...32).each do |y|
          id = @game.cell(x,y,z)
          next if id==0
          FACES.each do |f|
            next unless @game.cell(x+f[0],y+f[1],z+f[2])==0
            face(out,x,y,z,id,f)
          end
        end
      end
    end
    out
  end

  def actors
    out = []
    @game.actors.each do |p,id|
      x,y,z = p
      FACES.each { |f| face(out,x+0.12,y,z+0.12,id,f,0.76) }
      if id==7
        [-0.10,0.76].each do |a|
          FACES.each { |f| face(out,x+a,y+0.10,z+0.25,id,f,0.26) }
        end
      end
    end
    out
  end

  def frame
    [@camera[0]+0.5,@camera[1]+1.45,@camera[2]+0.5,@game.yaw,@game.pitch,
     @game.night? ? 1 : 0,@game.life,@game.food,@game.selected,@game.shells,@game.lights.size]+@game.bag[1,5]
  end

  def status
    x,_,z=@game.pos
    region = x<22 ? 'Sierra' : (x>43 ? 'Ruinas' : (z>43 ? 'Valle sur' : 'Campamento'))
    "#{region} | #{@game.message}"
  end

  # Native host persists a portable, strictly numeric snapshot (no eval).
  def dump
    v,seed,pos,yaw,pitch,bag,sel,lights,changes,life,food,turn,shells,mobs = @game.state
    [[v,seed],pos,[yaw,pitch],bag,[sel,life,food,turn,shells],
     lights.flatten,changes.to_a.flatten,mobs.flatten].map { |row| row.join(',') }.join("\n")
  end

  def self.groups(row, size)
    result=[]
    i=0
    while i<row.size
      result << row[i,size]
      i+=size
    end
    result
  end

  def self.load(raw)
    lines=raw.split("\n",-1)
    raise 'Invalid save' unless lines.size==8 && raw.size<2_000_000
    rows=lines.map { |line| line.empty? ? [] : line.split(',').map { |s| Float(s) } }
    raise 'Invalid save' unless rows[0].size==2 && rows[1].size==3 && rows[2].size==2 && rows[3].size==6 && rows[4].size==5
    raise 'Invalid save' unless rows[5].size%3==0 && rows[6].size%2==0 && rows[7].size%3==0
    v,seed=rows[0].map(&:to_i)
    pos=rows[1].map(&:to_i)
    yaw,pitch=rows[2]
    bag=rows[3].map(&:to_i)
    sel,life,food,turn,shells=rows[4].map(&:to_i)
    raise 'Invalid save' unless v==2 && pos[0].between?(0,63) && pos[2].between?(0,63) && pos[1].between?(1,31) && sel.between?(1,5) && bag.all? { |n| n>=0 } && life.between?(0,100) && food.between?(0,100) && turn>=0 && shells>=0
    lights=groups(rows[5].map(&:to_i),3)
    changes={}
    groups(rows[6].map(&:to_i),2).each { |key,id| changes[key]=id }
    mobs=groups(rows[7].map(&:to_i),3)
    new(RedQuest.restore([v,seed,pos,yaw,pitch,bag,sel,lights,changes,life,food,turn,shells,mobs]))
  end
end
