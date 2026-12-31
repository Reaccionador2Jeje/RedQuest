# RedQuest 0.4: server-side party, equipment, skills and instanced adventures.
module RedQuestOnline
  DUNGEONS = {
    'crypt'=>{'name'=>'Cripta de Ceniza','level'=>1,'wall'=>2,'boss_hp'=>180,'xp'=>120,'gold'=>45,'runes'=>1},
    'citadel'=>{'name'=>'Ciudadela de Cristal','level'=>3,'wall'=>4,'boss_hp'=>340,'xp'=>240,'gold'=>90,'runes'=>2}
  }.freeze
  RECIPES = {
    'weapon'=>[[2,2,10],[4,3,20],[6,5,35]],
    'armor'=>[[3,1,10],[6,2,20],[8,4,35]]
  }.freeze

  class DungeonZone < Zone
    attr_reader :kind,:owner,:participants,:contributions,:created,:completed,:config
    def initialize(id,kind,owner,now)
      @id,@kind,@owner,@created=id,kind,owner,now
      @config=DUNGEONS.fetch(kind);@name=@config['name']
      @world=RedQuest.new(1000+id)
      @revision=0;@journal=[];@participants={};@contributions={};@completed=false
      cells=Array.new(64*64*32,0)
      64.times do |z|
        64.times do |x|
          cells[@world.index(x,0,z)]=6
          cells[@world.index(x,1,z)]=2
          # Three chambers, connected by broad openings. Outer space is sealed.
          wall=x<3||x>60||z<12||z>51
          if kind=='crypt'
            wall||=([20,40].include?(x) && !z.between?(28,36))
            wall||=(x.between?(25,35) && [23,41].include?(z) && !x.between?(29,31))
          else
            # Citadel: zigzag passages through four rooms, unlike the crypt.
            wall||=(x==18 && !z.between?(18,26))
            wall||=(x==34 && !z.between?(38,46))
            wall||=(x==48 && !z.between?(27,35))
            wall||=(z==30 && x.between?(23,29))
          end
          if wall
            (2..7).each { |y| cells[@world.index(x,y,z)]=@config['wall'] }
          end
        end
      end
      # Decorative columns and crystal lamps; no copied game layout.
      [[14,20],[14,44],[29,19],[29,45],[49,21],[49,43]].each do |x,z|
        (2..4).each { |y| cells[@world.index(x,y,z)]=y==4 ? 5 : @config['wall'] }
      end
      @world.instance_variable_set(:@cells,cells)
      @world.instance_variable_set(:@changes,{})
      @world.instance_variable_set(:@lights,[])
      @world.dirty_chunks
      strength=kind=='crypt' ? 42 : 70
      positions=kind=='crypt' ? [[15,30],[16,35],[28,29],[31,35],[45,30],[47,35]] : [[15,23],[24,42],[28,20],[39,37],[42,25],[53,43]]
      @mobs=positions.map do |x,z|
        {'pos'=>[x,2,z],'hp'=>strength,'boss'=>false}
      end
      @mobs << {'pos'=>[55,2,32],'hp'=>@config['boss_hp'],'boss'=>true}
    end
    def spawn; [8,2,32]; end
    def complete!; @completed=true; end
  end

  module Adventure
    def adventure_setup
      @parties={};@instances={};@next_instance=100
      @players.each_value do |p|
        adventure_player(p)
        if p['zone']>=@zones.size
          p['zone']=p.delete('return_zone') || 0
          p['zone']=0 unless p['zone'].between?(0,@zones.size-1)
          p['pos']=@zones[p['zone']].spawn
        end
      end
    end
    def adventure_player(p)
      p['gear']||={'weapon'=>0,'armor'=>0,'runes'=>0}
      p['clears']||={}
      p['return_zone']=nil if p['zone']<@zones.size
      p
    end
    def zone_for(id)
      id<@zones.size ? @zones[id] : @instances[id]
    end
    def party_for(id)
      @parties.values.find { |g| g['members'].include?(id) }
    end
    def party_leave(id)
      g=party_for(id);return unless g
      g['members'].delete(id)
      g['leader']=g['members'].first if g['leader']==id
      @parties.delete(g['code']) if g['members'].empty?
    end
    def leave_dungeon(p)
      return unless p['zone']>=@zones.size
      old=p.delete('return_zone') || 0
      p['zone']=old.between?(0,@zones.size-1) ? old : 0
      p['pos']=@zones[p['zone']].spawn
      message(p,'Regresaste al campamento')
    end
    def adventure_logout(id)
      p=@players[id];return unless p
      leave_dungeon(p)
      party_leave(id)
    end
    def adventure_command(id,p,z,cmd)
      case cmd['op']
      when 'party_create'
        return message(p,'Ya estás en un grupo') if party_for(id)
        code=SecureRandom.hex(4)
        code=SecureRandom.hex(4) while @parties.key?(code)
        @parties[code]={'code'=>code,'leader'=>id,'members'=>[id]}
        message(p,"Grupo creado: #{code}")
      when 'party_join'
        code=cmd['code'].to_s.downcase
        g=@parties[code]
        return message(p,'Grupo no disponible') unless g && !party_for(id) && g['members'].size<4
        g['members']<<id;message(p,'Te uniste al grupo')
      when 'party_leave'
        return message(p,'Sal de la mazmorra antes de dejar el grupo') if z.is_a?(DungeonZone)
        party_leave(id);message(p,'Saliste del grupo')
      when 'dungeon_enter'
        kind=cmd['kind'];config=DUNGEONS[kind]
        return message(p,'Mazmorra desconocida') unless config
        return message(p,'Entra desde un campamento') if z.is_a?(DungeonZone) || !near(p['pos'],z.spawn,5)
        return message(p,"Requiere nivel #{config['level']}") if level(p)<config['level']
        group=party_for(id)
        owner=group ? group['code'] : id
        instance=@instances.values.find { |d| d.owner==owner && d.kind==kind && !d.completed }
        unless instance
          return message(p,'El líder debe abrir la mazmorra') if group && group['leader']!=id
          return message(p,'Demasiadas expediciones activas') if @instances.size>=16
          instance=DungeonZone.new(@next_instance,kind,owner,@clock.call)
          @instances[@next_instance]=instance;@next_instance+=1
        end
        return message(p,'Expedición llena') if instance.participants.size>=4 && !instance.participants.key?(id)
        instance.participants[id]=true;p['return_zone']=p['zone'];p['zone']=instance.id;p['pos']=instance.spawn
        message(p,"Explora #{instance.name}. Derrota a sus guardianes y al jefe.")
      when 'dungeon_exit'
        z.is_a?(DungeonZone) ? leave_dungeon(p) : message(p,'No estás en una mazmorra')
      when 'gear_craft'
        type=cmd['kind'];r=RECIPES[type]
        return message(p,'Fabrica equipo en un campamento') unless !z.is_a?(DungeonZone) && near(p['pos'],z.spawn,5)
        rank=p['gear'][type]
        return message(p,'Equipo desconocido o al máximo') unless r && rank && rank<3
        copper,crystal,gold=r[rank]
        return message(p,"Necesitas #{copper} cobre, #{crystal} cristal y #{gold} oro") unless p['bag'][3]>=copper && p['bag'][4]>=crystal && p['gold']>=gold
        return message(p,'Rango III requiere 1 runa de mazmorra') if rank==2 && p['gear']['runes']<1
        p['bag'][3]-=copper;p['bag'][4]-=crystal;p['gold']-=gold
        p['gear']['runes']-=1 if rank==2
        p['gear'][type]+=1;message(p,"Equipo #{type} rango #{rank+1}")
      when 'skill'
        use_skill(id,p,z)
      end
    end
    def use_skill(id,p,z)
      cd=@cooldowns[id];now=@clock.call
      return message(p,'Habilidad recargando') if now<(cd[:skill] || 0)
      cd[:skill]=now+8
      case p['role']
      when 'guardian'
        cd[:guard]=now+4;message(p,'Escudo activo por 4 segundos')
      when 'explorer'
        message(p,'Golpe potente: no hay enemigo cerca') unless attack(p,z,35)
      when 'artisan'
        group=party_for(id)
        targets=group ? group['members'].filter_map { |k| @active[k] && @players[k] }.select { |v| v['zone']==p['zone'] && near(p['pos'],v['pos'],8) } : [p]
        healed=targets.any? { |v| v['hp']<max_hp(v) }
        targets.each { |v| v['hp']=[v['hp']+35,max_hp(v)].min }
        z.contributions[id]=true if healed && z.is_a?(DungeonZone)
        message(p,"Restauración: #{targets.size} aliados")
      end
    end

    def damage_player(p,z,amount)
      id=p['name'].downcase
      cd=@cooldowns[id] || {}
      amount=[amount-p['gear']['armor']*3,1].max
      amount=[amount/3,1].max if @clock.call<(cd[:guard] || 0)
      p['hp']-=amount
      respawn(p,z) if p['hp']<=0
    end
    def attack(p,z,bonus=0)
      target=z.mobs.select { |m| near(m['pos'],p['pos'],2.2) }.min_by { |m| (m['pos'][0]-p['pos'][0])**2+(m['pos'][2]-p['pos'][2])**2 }
      return false unless target
      id=p['name'].downcase
      cd=@cooldowns[id] || {}
      now=@clock.call
      return true if bonus==0 && now<(cd[:attack] || 0)
      cd[:attack]=now+0.4
      if z.is_a?(DungeonZone) && target['boss'] && z.mobs.any? { |m| !m['boss'] }
        message(p,'El jefe está protegido. Derrota a los guardianes.')
        return true
      end
      damage=ROLES[p['role']][1]+level(p)*2+p['gear']['weapon']*6+bonus
      target['hp']-=damage
      z.contributions[id]=true if z.is_a?(DungeonZone)
      if target['hp']<=0
        z.mobs.delete(target);p['shells']+=1;p['gold']+=target['boss'] ? 25 : 4;p['xp']+=target['boss'] ? 80 : 15
        reward(p,'hunter')
        if z.is_a?(DungeonZone) && target['boss']
          z.complete!
          z.participants.each_key do |member|
            v=@players[member]
            next unless v && @active[member] && v['zone']==z.id && z.contributions[member]
            v['xp']+=z.config['xp'];v['gold']+=z.config['gold'];v['gear']['runes']+=z.config['runes']
            v['clears'][z.kind]=v['clears'].fetch(z.kind,0)+1
            message(v,"¡#{z.name} superada! +#{z.config['xp']} XP, #{z.config['runes']} runa(s).")
          end
        else
          message(p,target['boss'] ? '¡Guardián derrotado!' : 'Criatura derrotada +15 XP')
        end
      else
        message(p,"Ataque: #{target['hp']} HP restantes")
      end
      true
    end

    def adventure_snapshot(id,p,z)
      g=party_for(id)
      party=g ? {'code'=>g['code'],'leader'=>@players[g['leader']]['name'],'members'=>g['members'].map { |m| @players[m]['name'] }} : nil
      dungeon=z.is_a?(DungeonZone) ? {'name'=>z.name,'kind'=>z.kind,'remaining'=>z.mobs.size,'completed'=>z.completed,'boss_hp'=>z.mobs.find { |m| m['boss'] }&.fetch('hp',0) || 0} : nil
      {'party'=>party,'dungeon'=>dungeon,'gear'=>p['gear'].dup,'clears'=>p['clears'].dup,
       'adventures'=>DUNGEONS.map { |k,v| {'kind'=>k,'name'=>v['name'],'level'=>v['level']} },
       'skill_wait'=>[((@cooldowns[id][:skill] || 0)-@clock.call).ceil,0].max}
    end
    def dungeon_tick(now)
      @instances.delete_if do |_,z|
        present=@active.keys.map { |id| @players[id] }.select { |p| p['zone']==z.id }
        # No abandoned realms survive, and the life of a run is bounded.
        if now-z.created>1800
          present.each { |p| leave_dungeon(p);message(p,'Expedición expirada') }
          true
        elsif present.empty?
          now-z.created>120 || z.completed
        else
          z.mobs.each do |m|
            target=present.min_by { |p| (m['pos'][0]-p['pos'][0])**2+(m['pos'][2]-p['pos'][2])**2 }
            next unless target && near(m['pos'],target['pos'],12)
            if near(m['pos'],target['pos'],1.5)
              damage_player(target,z,m['boss'] ? 18 : 7)
            else
              x,y,b=m['pos']
              candidates=[[1,0],[-1,0],[0,1],[0,-1]].map { |dx,dz| [x+dx,b+dz] }.select { |u,v| u.between?(4,59) && v.between?(13,50) }.map { |u,v| [u,z.world.surface(u,v),v] }.select { |pos| (pos[1]-y).abs<=1 && z.mobs.none? { |o| o['pos']==pos } }
              m['pos']=candidates.min_by { |u,_,v| (u-target['pos'][0])**2+(v-target['pos'][2])**2 } || m['pos']
            end
          end
          false
        end
      end
    end
  end
end
