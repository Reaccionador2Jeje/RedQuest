# Authority for RedQuest Online. All actions are validated against server state.
require 'json'
require 'securerandom'
require 'digest'
require 'thread'
require_relative '../redquest'

module RedQuestOnline
  PROTOCOL = 3
  ROLES = {'guardian'=>[125,16], 'explorer'=>[100,20], 'artisan'=>[110,13]}.freeze
  REGIONS = [['Campamento de Brasa',42],['Sierra del Cobre',173],['Costa de Cristal',804]].freeze
  QUESTS = {'miner'=>['Extrae 5 bloques',5,35,20], 'hunter'=>['Derrota 3 criaturas',3,60,40], 'builder'=>['Coloca 5 bloques',5,40,25]}.freeze

  class Zone
    attr_reader :world,:name,:mobs,:revision,:id
    def initialize(id, data=nil)
      @id=id; @name,seed=REGIONS[id]
      @world=data ? RedQuest.restore(data) : QuestSession.enrich(RedQuest.new(seed))
      @mobs=[]; @revision=0; @journal=[]
      @world.dirty_chunks
    end
    def terrain
      @world.instance_variable_get(:@cells).join
    end
    def edits_after(rev)
      return nil if rev.nil? || rev < @revision-@journal.length || rev>@revision
      @journal.select { |r,_,_| r>rev }.flat_map { |_,k,v| [k,v] }
    end
    def record(key,value)
      @revision+=1
      @journal << [@revision,key,value]
      @journal.shift if @journal.length>2048
    end
    def spawn
      [32,[world.surface(32,32),29].min,32]
    end
  end

  class Realm
    attr_reader :players,:zones
    def initialize(path,clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) })
      @path,@clock=path,clock
      @mutex=Mutex.new
      data=File.file?(path) ? JSON.parse(File.read(path)) : {}
      raise 'Unsupported realm format' if data['version'] && data['version']!=1
      @players=data.fetch('players',{})
      @guilds=data.fetch('guilds',{})
      @market=data.fetch('market',{})
      @next_offer=data.fetch('next_offer',1)
      @zones=REGIONS.each_index.map { |i| Zone.new(i,data.fetch('zones',[])[i]) }
      @active={}; @cooldowns={}; @turn=data.fetch('turn',0)
      @last_tick=@clock.call; @last_save=@last_tick
      @random=Random.new
      adventure_setup
    end

    def login(name,role,token)
      @mutex.synchronize do
        raise 'Nombre inválido (3–20 letras, números o _)' unless name.is_a?(String) && /\A[a-zA-Z0-9_]{3,20}\z/.match?(name)
        id=name.downcase
        raise 'Este personaje ya está conectado' if @active[id]
        p=@players[id]
        issued=nil
        if p
          raise 'Credencial incorrecta' unless token.is_a?(String) && token.bytesize==64 && Digest::SHA256.hexdigest(token)==p['auth']
        else
          raise 'Clase inválida' unless ROLES.key?(role)
          raise 'Servidor lleno de personajes' if @players.size>=2000
          issued=SecureRandom.hex(32)
          p={'name'=>name,'auth'=>Digest::SHA256.hexdigest(issued),'role'=>role,'zone'=>0,'pos'=>@zones[0].spawn,
             'yaw'=>0.0,'pitch'=>-0.32,'bag'=>[0,10,0,0,0,0],'selected'=>1,'hp'=>ROLES[role][0],'food'=>100,
             'shells'=>2,'xp'=>0,'gold'=>25,'guild'=>'','progress'=>{'miner'=>0,'hunter'=>0,'builder'=>0},'claimed'=>[],
             'message'=>'Bienvenido a RedQuest Online'}
          adventure_player(p)
          @players[id]=p
          save_unlocked
        end
        adventure_player(p)
        @active[id]=true
        @cooldowns[id]={move:0.0,action:0.0,attack:0.0,last:@clock.call}
        [id,issued]
      end
    end

    def logout(id)
      @mutex.synchronize do
        adventure_logout(id)
        @active.delete(id);@cooldowns.delete(id);save_unlocked
      end
    end
    def level(p)
      [1+p['xp']/100,50].min
    end
    def max_hp(p)
      ROLES[p['role']][0]+(level(p)-1)*5
    end
    def reward(p,quest,amount=1)
      p['progress'][quest]=[p['progress'][quest]+amount,QUESTS[quest][1]].min
    end
    def message(p,text)
      p['message']=text
    end
    def near(a,b,dist)
      (a[0]-b[0])**2+(a[2]-b[2])**2<=dist*dist && (a[1]-b[1]).abs<=2
    end
    def peers(id,p)
      @active.keys.reject { |k| k==id }.map { |k| @players[k] }.select { |v| v['zone']==p['zone'] }
    end
    def prepare_world(id,p,z)
      w=z.world
      {pos:p['pos'].dup,yaw:p['yaw'],pitch:p['pitch'],bag:p['bag'].dup,selected:p['selected'],life:p['hp'],food:p['food'],
       shells:p['shells'],turn:@turn,mobs:z.mobs.map { |m| m['pos'] },visitors:peers(id,p).map { |v| v['pos'] }}.each do |k,v|
        w.instance_variable_set("@#{k}",v)
      end
      w
    end
    def copy_world(p,w)
      p['pos']=w.pos.dup;p['bag']=w.bag.dup;p['selected']=w.selected
      p['yaw']=w.yaw;p['pitch']=w.pitch
    end
    def world_action(id,p,z,key)
      return message(p,'No se puede modificar el terreno de una mazmorra') if z.is_a?(DungeonZone) && %w[x e].include?(key)
      w=prepare_world(id,p,z)
      if @cooldowns[id][:topdown] && %w[x e].include?(key)
        x,y,b=p['pos'];tx=x+Math.cos(p['yaw']).round;tz=b+Math.sin(p['yaw']).round
        hit=nil
        if tx.between?(0,63) && tz.between?(0,63)
          top=w.surface(tx,tz)-1
          if top.between?([y-3,0].max,[y+1,30].min)
            hit=[w.cell(tx,top,tz),[tx,top,tz],[tx,top+1,tz],1.0,1]
          end
        end
        w.instance_variable_set(:@map_target_set,true)
        w.instance_variable_set(:@map_target,hit)
      end
      target=w.target
      before=p['pos'].dup
      if key=='e' && target && (z.mobs.map { |m| m['pos'] }+peers(id,p).map { |v| v['pos'] }).any? { |x,y,b| [[x,y,b],[x,y+1,b]].include?(target[2]) }
        return message(p,'Espacio ocupado')
      end
      if %w[x e].include?(key) && target
        point=key=='x' ? target[1] : target[2]
        old=w.cell(*point)
        # Preserve the camp spawn and a small safe area.
        return message(p,'El campamento está protegido') if (point[0]-32).abs<=1 && (point[2]-32).abs<=1
        text=w.action(key)
        new_value=w.cell(*point)
        if old!=new_value
          z.record(w.index(*point),new_value)
          reward(p,key=='x' ? 'miner' : 'builder')
          p['xp']+=2
        end
      else
        text=w.action(key)
      end
      copy_world(p,w)
      if %w[w a s d].include?(key)
        p['food']=[p['food']-1,0].max if @random.rand(8)==0
        p['hp']-=[before[1]-p['pos'][1]-3,0].max*6
        respawn(p,z) if p['hp']<=0
      end
      message(p,text) unless text.nil? || text.empty?
    ensure
      w.instance_variable_set(:@map_target_set,false) if w
    end
    def respawn(p,z)
      p['pos']=z.spawn;p['hp']=max_hp(p);p['food']=75;p['gold']=[p['gold']-5,0].max
      message(p,'Has regresado al campamento (-5 oro)')
    end
    def do_action(id,p,z,key)
      case key
      when 'x'
        attack(p,z) || world_action(id,p,z,key)
      when 'e','c','1','2','3','4','5' then world_action(id,p,z,key)
      when 'f'
        return message(p,'No tienes raciones') if p['shells']<=0
        p['shells']-=1;p['food']=[p['food']+35,100].min;p['hp']=[p['hp']+30,max_hp(p)].min;message(p,'Ración consumida')
      when 'p'
        return leave_dungeon(p) if z.is_a?(DungeonZone)
        return message(p,'Viaja desde el campamento central') unless near(p['pos'],z.spawn,5)
        p['zone']=(p['zone']+1)%@zones.length;p['pos']=@zones[p['zone']].spawn
        message(p,"Llegaste a #{@zones[p['zone']].name}")
      when 't'
        use_skill(id,p,z)
      when 'r'
        q=QUESTS.keys.find { |k| !p['claimed'].include?(k) && p['progress'][k]>=QUESTS[k][1] }
        return message(p,'Completa una misión antes de reclamarla') unless q
        _,_,xp,gold=QUESTS[q];p['claimed']<<q;p['xp']+=xp;p['gold']+=gold
        message(p,"Misión completada +#{xp} XP +#{gold} oro")
      when 'b'
        return message(p,'Compra en el campamento: 5 oro') if z.is_a?(DungeonZone)
        return message(p,'Compra en el campamento: 5 oro') unless near(p['pos'],z.spawn,5) && p['gold']>=5
        p['gold']-=5;p['shells']+=1;message(p,'Compraste una ración')
      when 'v'
        return message(p,'Vende cobre en el campamento') if z.is_a?(DungeonZone)
        return message(p,'Vende cobre en el campamento') unless near(p['pos'],z.spawn,5) && p['bag'][3]>0
        p['bag'][3]-=1;p['gold']+=3;message(p,'Cobre vendido +3 oro')
      end
    end
    def guild(p,cmd)
      name=cmd['name']
      return message(p,'Nombre de gremio inválido') unless name.is_a?(String) && /\A[a-zA-Z0-9_]{3,20}\z/.match?(name)
      key=name.downcase
      if cmd['op']=='guild_create'
        return message(p,'Ya perteneces a un gremio o falta oro (15)') unless p['guild'].empty? && p['gold']>=15
        return message(p,'El gremio ya existe') if @guilds.key?(key)
        @guilds[key]={'name'=>name,'owner'=>p['name'],'members'=>[p['name']]};p['gold']-=15;p['guild']=key
        message(p,"Gremio #{name} creado")
      elsif cmd['op']=='guild_join'
        g=@guilds[key]
        return message(p,'Gremio no disponible') unless p['guild'].empty? && g && g['members'].size<32
        g['members']<<p['name'];p['guild']=key;message(p,"Te uniste a #{g['name']}")
      end
    end
    # Trades are escrowed: resources leave the seller immediately and gold
    # only moves when a server-validated purchase succeeds.
    def market(id,p,z,cmd)
      return message(p,'Usa el mercado desde un campamento') if z.is_a?(DungeonZone)
      return message(p,'Usa el mercado desde un campamento') unless near(p['pos'],z.spawn,5)
      case cmd['op']
      when 'market_list'
        item,qty,price=cmd.values_at('item','qty','price')
        return message(p,'Oferta inválida') unless item.is_a?(Integer) && item.between?(1,5) && qty.is_a?(Integer) && qty.between?(1,50) && price.is_a?(Integer) && price.between?(1,500)
        return message(p,'Inventario insuficiente') if p['bag'][item]<qty
        return message(p,'Mercado lleno') if @market.size>=200 || @market.values.count { |v| v['seller']==id }>=10
        p['bag'][item]-=qty
        key=@next_offer.to_s;@next_offer+=1
        @market[key]={'seller'=>id,'item'=>item,'qty'=>qty,'price'=>price}
        message(p,"Oferta ##{key} publicada")
      when 'market_buy','market_cancel'
        key=cmd['id'].to_s;offer=@market[key]
        return message(p,'Oferta inexistente') unless offer
        if cmd['op']=='market_cancel'
          return message(p,'No es tu oferta') unless offer['seller']==id
          p['bag'][offer['item']]+=offer['qty']
          @market.delete(key);message(p,'Oferta cancelada')
        else
          return message(p,'No puedes comprar tu oferta') if offer['seller']==id
          return message(p,'Oro insuficiente') if p['gold']<offer['price']
          seller=@players.fetch(offer['seller'])
          p['gold']-=offer['price'];seller['gold']+=offer['price'];p['bag'][offer['item']]+=offer['qty']
          @market.delete(key);message(p,'Compra completada')
        end
      end
    end
    def number(value)
      return 0.0 unless value.is_a?(Numeric) && value.finite?
      value.to_f
    end
    def request(id,cmd,cursor)
      @mutex.synchronize do
        raise 'Sesión no autenticada' unless @active[id]
        p=@players.fetch(id);z=zone_for(p['zone']);now=@clock.call;cd=@cooldowns[id]
        case cmd['op']
        when 'tick'
          f=number(cmd['f']).clamp(-1.0,1.0);s=number(cmd['s']).clamp(-1.0,1.0)
          # Looking and moving are separate. Movement is capped at 5 blocks/sec.
          cd[:topdown]=cmd['topdown']==true
          if cd[:topdown]
            # Cardinal map coordinates. W/north always decreases Z.
            dx=number(cmd['dx']);dy=number(cmd['dy'])
            if [dx.abs,dy.abs].max>0.025
              p['yaw']=dx.abs>=dy.abs ? (dx>0 ? 0.0 : Math::PI) : (dy>0 ? -Math::PI/2 : Math::PI/2)
            end
            moving=[f.abs,s.abs].max>0.25
            if moving
              p['yaw']=f.abs>=s.abs ? (f>0 ? -Math::PI/2 : Math::PI/2) : (s>0 ? 0.0 : Math::PI)
              p['pitch']=-0.32
              if now>=cd[:move]
                cd[:move]=now+0.18
                world_action(id,p,z,'w')
              end
            end
          else
            p['yaw']=(p['yaw']+number(cmd['dx']).clamp(-0.8,0.8))%(2*Math::PI)
            p['pitch']=(p['pitch']+number(cmd['dy']).clamp(-0.6,0.6)).clamp(-1.48,1.48)
            if now>=cd[:move] && [f.abs,s.abs].max>0.25
              cd[:move]=now+0.18
              world_action(id,p,z,f.abs>=s.abs ? (f>0 ? 'w' : 's') : (s>0 ? 'd' : 'a'))
            end
          end
          if cmd['action'].is_a?(String) && cmd['action'].bytesize==1 && now>=cd[:action]
            cd[:action]=now+0.18
            do_action(id,p,z,cmd['action'])
          end
        when 'guild_create','guild_join'
          if now>=cd[:action]
            cd[:action]=now+0.5
            guild(p,cmd)
          end
        when 'market_list','market_buy','market_cancel'
          if now>=cd[:action]
            cd[:action]=now+0.5
            market(id,p,z,cmd)
          end
        when 'party_create','party_join','party_leave','dungeon_enter','dungeon_exit','gear_craft','skill'
          if now>=cd[:action]
            cd[:action]=now+0.5
            adventure_command(id,p,z,cmd)
          end
        when 'poll'
        else raise 'Operación desconocida'
        end
        snapshot(id,p,cursor)
      end
    end
    def snapshot(id,p,cursor)
      z=zone_for(p['zone'])
      same=cursor[0]==z.id
      edits=same ? z.edits_after(cursor[1]) : nil
      friends=peers(id,p)
      rows=[p['pos'],[p['yaw'],p['pitch']],p['bag'],[p['selected'],p['hp'],p['food'],@turn,p['shells']],
            z.world.lights.flatten,z.mobs.map { |m| m['pos'] }.flatten,friends.map { |v| v['pos'] }.flatten]
      cursor.replace([z.id,z.revision])
      quests=QUESTS.map { |k,(title,goal,_,_)| "#{title} #{p['progress'][k]}/#{goal}#{p['claimed'].include?(k) ? ' ✓' : ''}" }
      status="#{z.name} | Nv #{level(p)} | XP #{p['xp']} | Oro #{p['gold']} | #{p['message']}"
      {'ok'=>true,'state'=>rows.map { |row| row.join(',') }.join("\n"),'terrain'=>edits.nil? ? z.terrain : '',
       'edits'=>edits.nil? ? '' : edits.join(','),'status'=>status,'players'=>friends.map { |v| v['name'] },
       'online'=>@active.size,'quests'=>quests,'guild'=>@guilds[p['guild']]&.fetch('name','') || '',
       'zone'=>z.id,'hp_max'=>max_hp(p),'market'=>@market.map { |key,v| v.merge('id'=>key,'seller'=>@players.fetch(v['seller'])['name']) }}.merge(adventure_snapshot(id,p,z))
    end
    def tick
      @mutex.synchronize do
        now=@clock.call
        return if now-@last_tick<0.75
        @last_tick=now;@turn+=1
        @zones.each do |z|
          present=@active.keys.map { |id| @players[id] }.select { |p| p['zone']==z.id }
          next if present.empty?
          if z.mobs.size<8 && @turn%4==1
            a,b=present.sample['pos'].values_at(0,2)
            x=(a+@random.rand(-8..8)).clamp(2,61);q=(b+@random.rand(-8..8)).clamp(2,61)
            pos=[x,z.world.surface(x,q),q]
            boss=z.id==2 && z.mobs.none? { |m| m['boss'] } && @turn%12==1
            z.mobs << {'pos'=>pos,'hp'=>boss ? 140 : 30,'boss'=>boss} unless near(pos,z.spawn,6) || pos[1]>29 || present.any? { |p| near(pos,p['pos'],3) }
          end
          z.mobs.each do |m|
            target=present.reject { |p| near(p['pos'],z.spawn,5) }.min_by { |p| (m['pos'][0]-p['pos'][0])**2+(m['pos'][2]-p['pos'][2])**2 }
            next unless target && near(m['pos'],target['pos'],15)
            if near(m['pos'],target['pos'],1.5)
              damage_player(target,z,m['boss'] ? 12 : 5)
            else
              x,y,b=m['pos']
              candidates=[[1,0],[-1,0],[0,1],[0,-1]].map { |dx,dz| [x+dx,b+dz] }.select { |u,v| u.between?(1,62) && v.between?(1,62) }.map { |u,v| [u,z.world.surface(u,v),v] }.select { |pos| (pos[1]-y).abs<=1 && !near(pos,z.spawn,5) && z.mobs.none? { |other| other['pos']==pos } }
              m['pos']=candidates.min_by { |u,_,v| (u-target['pos'][0])**2+(v-target['pos'][2])**2 } || m['pos']
            end
          end
          present.each do |p|
            p['food']=[p['food']-1,0].max if @turn%12==0
            p['hp']-=1 if p['food']==0
            p['hp']=[p['hp']+2,max_hp(p)].min if near(p['pos'],z.spawn,5) && @turn%3==0 && p['food']>0
            respawn(p,z) if p['hp']<=0
          end
        end
        dungeon_tick(now)
        if now-@last_save>=15
          save_unlocked;@last_save=now
        end
      end
    end
    def save
      @mutex.synchronize { save_unlocked }
    end
    def save_unlocked
      data={'version'=>1,'players'=>@players,'guilds'=>@guilds,'zones'=>@zones.map { |z| z.world.state },'turn'=>@turn,'market'=>@market,'next_offer'=>@next_offer}
      File.open(@path+'.tmp','w',0600) { |f| f.write(JSON.generate(data));f.flush;f.fsync }
      File.rename(@path+'.tmp',@path)
    end
  end
end

require_relative 'adventure'
RedQuestOnline::Realm.prepend(RedQuestOnline::Adventure)
