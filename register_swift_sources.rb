#!/usr/bin/env ruby
require 'xcodeproj'

root = File.expand_path('..', __dir__)
project_paths = Dir.glob(File.join(root, '*.xcodeproj', 'project.pbxproj'))
abort('ERROR: не найден ModMyIPA.xcodeproj/project.pbxproj') if project_paths.empty?
project_path = project_paths.first.sub('/project.pbxproj', '')
project = Xcodeproj::Project.open(project_path)
target = project.targets.find { |item| item.name == 'ModMyIPA' }
abort("ERROR: target 'ModMyIPA' не найден в Xcode-проекте") unless target

group = project.main_group.find_subpath('ModMyIPA', true)
abort("ERROR: не удалось получить группу исходников ModMyIPA") unless group

%w[AppStoreBundleLookup.swift AppStoreBundleLinkField.swift].each do |filename|
  file_ref = group.files.find { |item| item.path == filename }
  file_ref ||= group.new_file(filename)

  already_in_sources = target.source_build_phase.files_references.include?(file_ref)
  target.source_build_phase.add_file_reference(file_ref) unless already_in_sources
  puts "Registered #{filename} in target #{target.name}"
end

project.save
