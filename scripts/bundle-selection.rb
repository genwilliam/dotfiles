# frozen_string_literal: true

# Read the same declarations as the ordinary Brew Bundle installation and
# write a temporary Brewfile containing only the chosen entries.
class BundleSelection
  def initialize
    @entries = {}
    @taps = {}
  end

  def read(file)
    @cask_args = {}
    instance_eval(File.read(file), file, 1)
  end

  def brew(name, options = {})
    @entries[[:brew, name]] = options
  end

  def cask_args(options)
    @cask_args.merge!(options)
  end

  def cask(name, options = {})
    @entries[[:cask, name]] = options.merge(args: @cask_args.merge(options.fetch(:args, {})))
  end

  def vscode(name, options = {})
    @entries[[:vscode, name]] = options
  end

  def tap(name, *options)
    @taps[name] = options
  end

  def list(kind)
    @entries.keys.each do |type, name|
      puts name if type == kind
    end
  end

  def render(kind, names)
    names.each do |name|
      abort "Unknown package: #{name}" unless @entries.key?([kind, name])
    end
    @taps.each do |name, options|
      next unless names.any? { |package| package.start_with?("#{name}/") }

      puts "tap #{([name] + options).map(&:inspect).join(', ')}"
    end
    names.each do |name|
      options = @entries.fetch([kind, name])
      puts "#{kind} #{name.inspect}, #{options.inspect}"
    end
  end
end

operation, kind, repo, *names = ARGV
abort "Invalid package selection arguments" unless %w[list render].include?(operation) &&
  %w[brew cask vscode].include?(kind) && repo

ENV["DOTFILES_BUNDLE_GROUP"] = "all"
inventory = BundleSelection.new
%w[Brewfile Brewfile.local].each do |name|
  file = File.join(repo, name)
  next if name == "Brewfile.local" && !File.file?(file)

  inventory.read(file)
end
if operation == "list"
  inventory.list(kind.to_sym)
else
  inventory.render(kind.to_sym, names)
end
