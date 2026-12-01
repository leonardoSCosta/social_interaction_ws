SHELL := /bin/bash

# Configurações do ROS2 e do Robô
ROS_DISTRO ?= humble
ROS_DOMAIN_ID ?= 42
ROBOT_NAME ?= slinky_pro
MAP_NAME ?= sala_residentes_1-30_09
# aws-robomaker-bookstore-world
WORKSPACE_ROOT ?= $(CURDIR)
LOCALHOST_ON ?= 1

# Argumentos extras para o launch
SIM_GUI ?= false
LAUNCH_RVIZ ?= true
USE_SIM_TIME ?= true
PEDESTRIANS ?= false
NUM_PEDESTRIANS ?= 4
PEDESTRIANS_SEED ?= -1
RVIZ_CONFIG ?= $(WORKSPACE_ROOT)/src/socialdroids/robot_nav/config/rviz/navigation.rviz
NAV_CONFIG ?= $(WORKSPACE_ROOT)/src/socialdroids/robot_nav/config/navigation.yaml

export ROS_DOMAIN_ID
export WORKSPACE_ROOT

ROS_ENV = source /opt/ros/$(ROS_DISTRO)/setup.bash && \
          if [ -f "$(WORKSPACE_ROOT)/install/setup.bash" ]; then source "$(WORKSPACE_ROOT)/install/setup.bash"; fi && \
          export ROS_DOMAIN_ID=$(ROS_DOMAIN_ID) && \
          export ROS_LOCALHOST_ONLY=$(LOCALHOST_ON) && \
          export WORKSPACE_ROOT="$(WORKSPACE_ROOT)"

.PHONY: help build clean bringup bringup-sim bringup-real pedestrians rviz nav2_config nav2-config ros_logs test record_bag

help: ## Mostra os comandos disponíveis
	@echo "Comandos disponíveis no workspace (ROS_DOMAIN_ID=$(ROS_DOMAIN_ID), ROBOT_NAME=$(ROBOT_NAME)):"
	@grep -E '^[a-zA-Z0-9_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2}'

build: ## Compila todos os pacotes do workspace
	source /opt/ros/$(ROS_DISTRO)/setup.bash && \
	colcon build --symlink-install --cmake-args -DCMAKE_BUILD_TYPE=Release

clean: ## Remove as pastas build, install e log
	rm -rf build install log

bringup: bringup-sim ## Sobe a stack do ROS2 (padrão: simulação com o mapa aws-robomaker-bookstore-world)

bringup-sim: ## Sobe a stack em modo simulação (Gazebo + Nav2) com o mapa configurado
	$(ROS_ENV) && \
	ros2 launch officebot_nav bringup_navigation.launch.py \
		robot_name:=$(ROBOT_NAME) \
		map_name:=$(MAP_NAME) \
		simulation_enable:=true \
		simulation_gui:=$(SIM_GUI) \
		gui_rviz_enable:=$(LAUNCH_RVIZ) \
		pedestrians_enable:=$(PEDESTRIANS) \
		num_pedestrians:=$(NUM_PEDESTRIANS) \
		pedestrians_seed:=$(PEDESTRIANS_SEED) \
		gui_rviz_file:="./src/socialdroids/robot_nav/config/rviz/social_navigation.rviz" \
		enable_top_rgb_camera:=true

pedestrians: ## Spawna pedestres aleatórios no Gazebo em execução (ex: make pedestrians NUM_PEDESTRIANS=5)
	$(ROS_ENV) && \
	ros2 launch pedestrian_sim pedestrians.launch.py \
		num_pedestrians:=$(NUM_PEDESTRIANS) \
		use_sim_time:=$(USE_SIM_TIME) \
		seed:=$(PEDESTRIANS_SEED)

bringup-real: ## Sobe a stack para o robô real (Sensores + Nav2) com o mapa configurado
	$(ROS_ENV) && \
	ros2 launch officebot_nav bringup_navigation.launch.py \
		robot_name:=$(ROBOT_NAME) \
		map_name:=$(MAP_NAME) \
		simulation_enable:=false \
		gui_rviz_enable:=$(LAUNCH_RVIZ) \
		gui_rviz_file:="./src/socialdroids/robot_nav/config/rviz/social_navigation.rviz" \
		enable_top_rgb_camera:=true \
		enable_top_lidar:=false

rviz: ## Abre o RViz2 com a configuração de navegação
	$(ROS_ENV) && \
	ros2 run rviz2 rviz2 -d "$(RVIZ_CONFIG)" --ros-args -p use_sim_time:=$(USE_SIM_TIME)

nav2_config: ## Abre a interface gráfica do nav2_config
	$(ROS_ENV) && \
	ros2 run nav2_config gui

ros_logs:
	$(ROS_ENV) && \
	ros2 run swri_console swri_console

nav2-config: nav2_config ## Alias para nav2_config

test: ## Executa os testes automatizados dos pacotes
	$(ROS_ENV) && \
	pytest src/socialdroids/robot_description/tests/test_workspace_paths.py && \
	pytest src/socialdroids/robot_nav/tests/test_workspace_paths.py src/socialdroids/robot_nav/tests/test_bringup_navigation_launch.py

record_bag:
	$(ROS_ENV) && \
	ros2 bag record \
  	/base_scan_front_filtered \
  	/odometry/filtered \
  	/tf /tf_static \
  	/map /keepout_filter_mask \
  	/camera_rgb_top/image_raw /camera_rgb_top/camera_info \
  	/camera/camera/aligned_depth_to_color/image_raw \
  	/camera/camera/aligned_depth_to_color/camera_info
