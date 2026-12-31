require_relative 'client'
host,name,role=ARGV
abort 'Uso: ruby online/console.rb HOST NOMBRE guardian|explorer|artisan' unless name
client=RedQuestOnline::Client.new(host,Integer(ENV.fetch('REDQUEST_PORT','4190')),name,role||'explorer')
puts 'Comandos: w/a/s/d, x/e/c/f, p viajar, r misión, b comprar, v vender, 1–5, guild_create NOMBRE, guild_join NOMBRE, sell MATERIAL CANTIDAD PRECIO, buy ID, cancel ID, market, party, join CÓDIGO, leave, crypt, citadel, exit, weapon, armor, skill, q'
begin
  loop do
    sleep 0.2
    result=client.drain.last
    if result
      puts result['status']
      puts "Grupo: #{result['party']} | Mazmorra: #{result['dungeon']} | Equipo: #{result['gear']}"
      puts "Jugadores: #{result['online']} | #{result['quests'].join(' | ')} | Gremio: #{result['guild']}"
    end
    abort client.error if client.error
    next unless IO.select([$stdin],nil,nil,0.2)
    line=$stdin.gets&.strip
    break if line.nil? || line=='q'
    cmd,arg=line.split(' ',2)
    if %w[guild_create guild_join].include?(cmd)
      client.guild(cmd,arg)
    elsif cmd=='sell'
      item,qty,price=arg.to_s.split.map(&:to_i)
      client.command({'op'=>'market_list','item'=>item,'qty'=>qty,'price'=>price})
    elsif %w[buy cancel].include?(cmd)
      client.command({'op'=>cmd=='buy' ? 'market_buy' : 'market_cancel','id'=>arg})
    elsif cmd=='market'
      (result && result['market'] || []).each { |offer| puts "#{offer['id']} #{offer['seller']} material #{offer['item']} x#{offer['qty']} | #{offer['price']} oro" }
    elsif %w[w a s d].include?(cmd)
      client.input(cmd=='w' ? 1 : cmd=='s' ? -1 : 0,cmd=='d' ? 1 : cmd=='a' ? -1 : 0,0,0)
      sleep 0.22;client.input(0,0,0,0)
    elsif client.text_command(line)
      # Structured adventure command queued.
    else
      client.action(cmd)
    end
  end
ensure
  client.close
end
