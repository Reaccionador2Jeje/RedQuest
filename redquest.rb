# frozen_string_literal: true
require 'json'
require_relative 'lib/world'
require_relative 'lib/software'
require_relative 'lib/session'

class RedQuest
  def save(path)
    File.write(path+'.tmp', JSON.generate(state))
    File.rename(path+'.tmp',path)
  end

  def self.load(path)
    restore(JSON.parse(File.read(path)))
  end
end

require_relative 'play' if $PROGRAM_NAME==__FILE__
