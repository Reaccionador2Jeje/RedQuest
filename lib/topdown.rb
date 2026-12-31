# Original 2D tile/sprite renderer shared by CRuby and mruby.
# Vertices are x,z,0,r,g,b; no perspective, voxel side faces or lighting pass.
class QuestSession
  MAP_COLORS = [[0.13,0.15,0.19],[0.65,0.42,0.26],[0.42,0.43,0.48],
                [0.77,0.48,0.26],[0.32,0.60,0.69],[0.85,0.71,0.32],[0.23,0.26,0.30]].freeze
  HERO = [
    '...HH...',
    '..HHHH..',
    '..FEEF..',
    '.AACCAA.',
    '.AACCAA.',
    '...BB...',
    '..B..B..',
    '..S..S..'
  ].freeze
  CRAB = [
    '........',
    '.R....R.',
    'RRR..RRR',
    '.RRRRRR.',
    '.REERE..',
    '.RRRRRR.',
    '..R..R..',
    '........'
  ].freeze

  def tile_quad(out,x,z,w,h,color)
    r,g,b=color
    [[x,z],[x+w,z],[x+w,z+h],[x,z],[x+w,z+h],[x,z+h]].each do |a,c|
      out.concat([a,c,0.0,r,g,b])
    end
  end

  def top_mesh(chunk)
    out=[]
    sx,sz=(chunk%4)*16,(chunk/4)*16
    (sz...sz+16).each do |z|
      (sx...sx+16).each do |x|
        h=@game.surface(x,z)-1
        id=@game.cell(x,h,z)
        base=MAP_COLORS[id] || MAP_COLORS[0]
        shade=(0.91+((x*13+z*7)%5)*0.025+(h-5)*0.016).clamp(0.72,1.16)
        color=base.map { |c| (c*shade).clamp(0.0,1.0) }
        tile_quad(out,x,z,1,1,color)
        # Dark southern edge for cliffs and a small pixel texture per tile.
        if h>@game.surface(x,z+1)-1 && z<63
          tile_quad(out,x,z+0.80,1,0.20,color.map { |c| c*0.62 })
        end
        if h>@game.surface(x+1,z)-1 && x<63
          tile_quad(out,x+0.88,z,0.12,0.8,color.map { |c| c*0.72 })
        end
        if id==3 || id==4 || id==5
          tile_quad(out,x+0.26,z+0.22,0.26,0.22,color.map { |c| [c+0.15,1.0].min })
          tile_quad(out,x+0.58,z+0.58,0.15,0.15,color.map { |c| [c+0.12,1.0].min })
        elsif (x*5+z*3)%4==0
          tile_quad(out,x+0.21,z+0.35,0.15,0.13,color.map { |c| c*0.87 })
        end
      end
    end
    out
  end

  def top_sprite(out,x,z,kind,local=false)
    colors={'H'=>[0.17,0.12,0.10],'F'=>[0.91,0.68,0.45],'E'=>[0.10,0.12,0.16],
            'A'=>local ? [0.28,0.74,0.91] : [0.40,0.80,0.46],
            'C'=>local ? [0.12,0.40,0.68] : [0.20,0.45,0.25],
            'B'=>[0.25,0.24,0.35],'S'=>[0.12,0.13,0.16],'R'=>[0.89,0.24,0.25]}
    tile_quad(out,x+0.12,z+0.76,0.76,0.20,[0.14,0.15,0.18])
    sprite=kind==7 ? CRAB : HERO
    sprite.each_with_index do |line,row|
      line.chars.each_with_index do |ch,col|
        color=colors[ch]
        tile_quad(out,x+0.06+col*0.11,z-0.05+row*0.11,0.11,0.11,color) if color
      end
    end
  end

  def top_actors
    out=[]
    @game.actors.sort_by { |p,_| p[2] }.each do |p,id|
      top_sprite(out,p[0],p[2],id)
    end
    # Local hero is drawn at the interpolated camera position.
    x,z=@camera[0],@camera[2]
    top_sprite(out,x,z,8,true)
    # A visible facing marker in the adjacent tile.
    dx=Math.cos(@game.yaw).round;dz=Math.sin(@game.yaw).round
    a=x+dx;b=z+dz
    c=[0.98,0.87,0.45]
    tile_quad(out,a+0.08,b+0.08,0.84,0.055,c)
    tile_quad(out,a+0.08,b+0.865,0.84,0.055,c)
    tile_quad(out,a+0.08,b+0.08,0.055,0.84,c)
    tile_quad(out,a+0.865,b+0.08,0.055,0.84,c)
    out
  end
end
