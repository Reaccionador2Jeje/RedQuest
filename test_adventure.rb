require 'tmpdir'
require_relative 'online/realm'

def check(c,label)
  raise label unless c
end
Dir.mktmpdir do |dir|
  path=File.join(dir,'realm.json')
  now=100.0
  realm=RedQuestOnline::Realm.new(path,clock: -> {now})
  players={}
  %w[Cris Adel Luna Sol Rio].each_with_index do |name,i|
    id,token=realm.login(name,i==0 ? 'guardian' : i==1 ? 'artisan' : 'explorer',nil)
    players[id]=token
  end
  cursors=players.keys.to_h { |id| [id,[nil,nil]] }
  send_cmd=lambda do |id,op,extra={}|
    now+=0.8
    realm.request(id,{'op'=>op}.merge(extra),cursors[id])
  end
  a,b,c,d,e=players.keys
  group=send_cmd.call(a,'party_create')['party']
  code=group['code']
  check(code.size==8,'bad party code')
  check(send_cmd.call(b,'party_join',{'code'=>code})['party']['members'].size==2,'join failed')
  send_cmd.call(c,'party_join',{'code'=>code})
  send_cmd.call(d,'party_join',{'code'=>code})
  check(send_cmd.call(e,'party_join',{'code'=>code})['party'].nil?,'fifth party member accepted')
  check(send_cmd.call(b,'dungeon_enter',{'kind'=>'crypt'})['dungeon'].nil?,'non-leader opened dungeon')
  check(send_cmd.call(a,'dungeon_enter',{'kind'=>'citadel'})['dungeon'].nil?,'level gate bypass')
  initial=send_cmd.call(a,'dungeon_enter',{'kind'=>'crypt'})
  check(initial['dungeon']['remaining']==7 && initial['terrain'].size==131072,'invalid dungeon')
  check(initial['zone']>=100,'not instance')
  second=send_cmd.call(b,'dungeon_enter',{'kind'=>'crypt'})
  check(second['zone']==initial['zone'],'party did not join same instance')
  check(send_cmd.call(c,'dungeon_enter',{'kind'=>'crypt'})['zone']==initial['zone'],'third member missing')
  check(send_cmd.call(d,'dungeon_enter',{'kind'=>'crypt'})['zone']==initial['zone'],'fourth member missing')
  send_cmd.call(c,'dungeon_exit');send_cmd.call(d,'dungeon_exit')
  solo=send_cmd.call(e,'dungeon_enter',{'kind'=>'crypt'})
  check(solo['zone']!=initial['zone'],'instances not isolated')
  send_cmd.call(e,'dungeon_exit')
  realm.players[e]['xp']=200
  citadel=send_cmd.call(e,'dungeon_enter',{'kind'=>'citadel'})
  check(citadel['dungeon']['boss_hp']==340 && citadel['terrain']!=initial['terrain'],'citadel layout or boss invalid')
  z=realm.zone_for(initial['zone'])
  p=realm.players[a];q=realm.players[b]
  # Test harness places players next to enemies; clients cannot set position.
  boss=z.mobs.find { |m| m['boss'] }
  p['pos']=boss['pos'].dup
  initial_hp=boss['hp']
  send_cmd.call(a,'tick',{'action'=>'x'})
  check(boss['hp']==initial_hp,'boss gate ignored')
  check(send_cmd.call(a,'party_leave')['party']!=nil,'left party inside dungeon')
  # Kill six guardians individually using legitimate attack commands.
  z.mobs.reject { |m| m['boss'] }.dup.each_with_index do |mob,i|
    id=i.even? ? a : b
    realm.players[id]['pos']=mob['pos'].dup
    12.times do
      break unless z.mobs.include?(mob)
      send_cmd.call(id,'tick',{'action'=>'x'})
    end
    check(!z.mobs.include?(mob),'guardian survived')
  end
  p['pos']=boss['pos'].dup
  before=p['gear']['runes']
  before_other=q['gear']['runes']
  20.times do
    break if z.completed
    send_cmd.call(a,'tick',{'action'=>'x'})
  end
  check(z.completed,'boss not defeated')
  check(p['gear']['runes']==before+1 && q['gear']['runes']==before_other+1,'missing party reward')
  check(p['clears']['crypt']==1,'missing completion')
  send_cmd.call(a,'tick',{'action'=>'x'})
  check(p['gear']['runes']==before+1,'duplicate reward')
  check(send_cmd.call(c,'dungeon_enter',{'kind'=>'crypt'})['dungeon'].nil?,'nonleader reopened completed run')
  send_cmd.call(a,'dungeon_exit')
  check(p['zone']==0,'return region incorrect')
  p['bag'][3]=20;p['bag'][4]=20;p['gold']=100
  check(send_cmd.call(a,'gear_craft',{'kind'=>'weapon'})['gear']['weapon']==1,'craft failed')
  check(p['bag'][3]==18 && p['gold']==90,'recipe not charged')
  check(send_cmd.call(a,'skill')['skill_wait']>0,'skill cooldown missing')
  old=p['hp']
  realm.damage_player(p,realm.zone_for(p['zone']),12)
  check(old-p['hp']==4,'guardian shield did not mitigate')
  send_cmd.call(a,'gear_craft',{'kind'=>'weapon'})
  send_cmd.call(a,'gear_craft',{'kind'=>'weapon'})
  check(p['gear']['weapon']==3 && p['gear']['runes']==0,'rank III rune cost')
  # Saving while an expedition exists and restarting recovers public position and gear.
  realm.save
  copy=RedQuestOnline::Realm.new(path,clock: -> {now})
  check(copy.players[b]['zone']==0 && copy.players[e]['zone']==0,'restart stranded dungeon player')
  check(copy.players[a]['gear']['weapon']==3 && copy.players[a]['clears']['crypt']==1,'gear progression lost')
  # Gear is kept on authenticated re-login; parties are intentionally ephemeral.
  id,_=copy.login('Cris','guardian',players[a])
  check(copy.request(id,{'op'=>'poll'},[nil,nil])['party'].nil?,'party persisted unexpectedly')
  puts 'OK: four-player groups, isolated dungeons, level/boss gates, one-time party rewards, gear crafting, skill mitigation, restart recovery'
end
