#!/usr/bin/env -S godot --headless --script
# Validation script to get Android export configuration errors

@tool
extends SceneTree

func _init():
	# Load the project
	var project_settings = ProjectSettings.get_singleton()
	
	# Get the Android export platform
	var export_platform = EditorExport.get_export_platform_by_name("Android")
	if not export_platform:
		print("ERROR: Android export platform not found")
		quit(1)
	
	# Get the export preset
	var preset = export_platform.get_export_preset(0)  # First preset
	if not preset:
		print("ERROR: No export preset found for Android")
		quit(1)
	
	print("Export preset name: ", preset.get_name())
	print("Export preset platform: ", preset.get_platform())
	
	# Check configuration validity
	var errors = []
	export_platform.get_config_errors(preset, errors)
	
	if errors.size() > 0:
		print("CONFIGURATION ERRORS:")
		for error in errors:
			print("  - ", error)
	else:
		print("No configuration errors found")
	
	# Also check project-level validation
	var project_errors = []
	export_platform.get_project_errors(project_errors)
	if project_errors.size() > 0:
		print("PROJECT ERRORS:")
		for error in project_errors:
			print("  - ", error)
	else:
		print("No project errors found")
	
	var exit_code = 1 if errors.size() > 0 else 0
	quit(exit_code)