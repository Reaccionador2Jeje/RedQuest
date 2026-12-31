class RedQuest
  def pixels(scale=4)
    width,height = 800/scale,436/scale
    co,si = Math.cos(@yaw),Math.sin(@yaw)
    cp,sp = Math.cos(@pitch),Math.sin(@pitch)
    sky = night? ? [51,49,86] : [255,190,139]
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
      horizon = night? ? 0x282444 : ((255-155*t).to_i<<16)|((190-19*t).to_i<<8)|(139+102*t).to_i
      line = []
      width.times do |col|
        u = (col-width/2)*1.6/width
        dx,dz = co*f-si*u,si*f+co*u
        hit = ray(dx,dy,dz)
        color = horizon
        if hit
          id,(x,y,z),_,distance,side = hit
          hash = (x*7+y*3+z)%5
          if distance < 13
            a = ((side==0 ? dz : dx)*distance*8+4).floor
            b = (side==1 ? dz*distance*8+4 : dy*distance*8+4.4).floor
            grain = (a*37+b*17+a*b*3+x+z)%13
            hash = 6 if grain<2
            hash = 8 if a%8==0 || b%8==0
          end
          if id==7 && distance < 13 && side!=1 && b%8==5 && [2,5].include?(a%8)
            line.concat([0x25162b]*scale)
            next
          end
          key = (((id*3+side)*9+hash)*32)+distance.to_i
          color = palette[key] ||= begin
            shade = [0.78,1.0,0.63][side]-hash*0.034
            shade *= 0.48 if night?
            shade = 1.0-hash*0.022 if [4,5,7,8].include?(id)
            fog = (distance/28)**2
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
    w.present(pixels,4) do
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
