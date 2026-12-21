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
SOCIAL_RVIZ_CONFIG ?= $(WORKSPACE_ROOT)/src/socialdroids/robot_nav/config/rviz/social_navigation.rviz
NAV_CONFIG ?= $(WORKSPACE_ROOT)/src/socialdroids/robot_nav/config/navigation.yaml
SOCIAL_PERCEPTION_CONFIG ?= $(WORKSPACE_ROOT)/src/phd/social_perception/config/social_perception.yaml
PROXEMIC_TUNE_CONFIG ?= $(WORKSPACE_ROOT)/src/phd/social_perception/config/proxemic_tuning_costmap.yaml

# Parametros para os comandos de tuning com bag (make tune_bag / tune_lidar / tune_body / tune_tracker <bag>)
STAGE ?= all
BAG_RATE ?= 1.0
BAG_LOOP ?= true
ENABLE_LIDAR ?=
ENABLE_BODY ?=
PROXEMIC_COSTMAP ?=
BAG_ARGS ?=
ANNOTATOR_PORT ?= 8765

TUNE_GOALS := tune_bag tune_lidar tune_body tune_tracker
ifneq ($(filter $(firstword $(MAKECMDGOALS)),$(TUNE_GOALS)),)
  TUNE_BAG_ARGS := $(wordlist 2,$(words $(MAKECMDGOALS)),$(MAKECMDGOALS))
  ifneq ($(TUNE_BAG_ARGS),)
    .PHONY: $(TUNE_BAG_ARGS)
    $(eval $(TUNE_BAG_ARGS):;@:)
  endif
endif
BAG ?= $(firstword $(TUNE_BAG_ARGS))

export ROS_DOMAIN_ID
export WORKSPACE_ROOT

ROS_ENV = source /opt/ros/$(ROS_DISTRO)/setup.bash && \
          if [ -f "$(WORKSPACE_ROOT)/install/setup.bash" ]; then source "$(WORKSPACE_ROOT)/install/setup.bash"; fi && \
          export ROS_DOMAIN_ID=$(ROS_DOMAIN_ID) && \
          export ROS_LOCALHOST_ONLY=$(LOCALHOST_ON) && \
          export WORKSPACE_ROOT="$(WORKSPACE_ROOT)"

.PHONY: help build clean bringup bringup-sim bringup-real pedestrians rviz nav2_config nav2-config ros_logs test record_bag record_nav_bag tune_bag tune_lidar tune_body tune_tracker show_people plotjuggler update_amcl calibrate_cam compile_sounds annotate_map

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

record_bag: ## Grava os topicos de sensores, TF e mapa necessarios para o tuning offline
	$(ROS_ENV) && \
	ros2 bag record \
  	/base_scan_front_filtered \
  	/odometry/filtered \
  	/tf /tf_static \
  	/map /keepout_filter_mask \
  	/camera_rgb_top/image_raw /camera_rgb_top/camera_info \
  	/camera/camera/aligned_depth_to_color/image_raw \
  	/camera/camera/aligned_depth_to_color/camera_info

record_nav_bag: ## Grava os topicos de sensores, TF e mapa necessarios para o tuning offline
	$(ROS_ENV) && \
  ros2 bag record \
  /base_scan_front_filtered \
  /odometry/filtered \
  /tf /tf_static \
  /map /keepout_filter_mask \
  /camera_rgb_top/image_raw /camera_rgb_top/camera_info \
  /local_costmap/costmap /local_costmap/costmap_updates \
          /local_costmap/published_footprint /controller_server/social_momentum_markers /trajectories \
          /social_perception/lidar_markers /social_perception/markers /social_perception/body_markers \
          /social_perception/lock_markers /recovery/trajectory /camera/camera/color/image_raw

define RUN_TUNE_STAGE
	@if [ -z "$(BAG)" ]; then \
		echo "Erro: informe o caminho da bag."; \
		echo "Uso:  make $@ <caminho_da_bag> [BAG_RATE=1.0] [BAG_LOOP=true]"; \
		exit 1; \
	fi
	$(ROS_ENV) && \
	python3 "$(WORKSPACE_ROOT)/src/phd/social_perception/scripts/tune_bag_runner.py" \
		--bag "$(BAG)" \
		--stage "$(1)" \
		--rviz-config "$(SOCIAL_RVIZ_CONFIG)" \
		--params-file "$(SOCIAL_PERCEPTION_CONFIG)" \
		--proxemic-params-file "$(PROXEMIC_TUNE_CONFIG)" \
		--rate "$(BAG_RATE)" \
		--loop "$(BAG_LOOP)" \
		--enable-rviz "$(LAUNCH_RVIZ)" \
		--enable-lidar "$(ENABLE_LIDAR)" \
		--enable-body "$(ENABLE_BODY)" \
		--enable-proxemic-costmap "$(PROXEMIC_COSTMAP)" \
		--bag-args "$(BAG_ARGS)"
endef

tune_lidar: ## Valida isoladamente a Etapa 1 (apenas lidar_leg_detector_node + RViz + bag)
	$(call RUN_TUNE_STAGE,lidar)

tune_body: ## Valida isoladamente a Etapa 2 (apenas body_detector_2d_node + RViz + bag)
	$(call RUN_TUNE_STAGE,body)

tune_tracker: ## Valida a Etapa 3 (fusao LiDAR + Camera + pedestrian_tracker_node + RViz + bag)
	$(call RUN_TUNE_STAGE,tracker)

tune_bag: ## Valida o pipeline completo (Percepcao Social + Costmap Proxemico + RViz + bag; aceita STAGE=lidar|body|tracker|all)
	$(call RUN_TUNE_STAGE,$(STAGE))

plotjuggler:
	$(ROS_ENV) && \
		ros2 run plotjuggler plotjuggler

show_people:
	$(ROS_ENV) && \
		ros2 topic echo /people --csv > people_log.csv

update_amcl:
	$(ROS_ENV) && \
	ros2 service call /request_nomotion_update std_srvs/srv/Empty

calibrate_cam:
	$(ROS_ENV) && \
	ros2 run camera_calibration cameracalibrator --size 10x7 --square 0.025 --ros-args -r image:=/camera_rgb_top/image_raw -r camera:=/camera_rgb_top

compile_sounds: ## Compila os scripts .sonic-pi de social_interfaces em arquivos .wav (aceita SOUND_FORMAT=wav|mp3)
	python3 "$(WORKSPACE_ROOT)/src/phd/social_interfaces/scripts/compile_sonic_pi.py" \
		--src-dir "$(WORKSPACE_ROOT)/src/phd/social_interfaces/sounds/src" \
		--out-dir "$(WORKSPACE_ROOT)/src/phd/social_interfaces/sounds/compiled" \
		--format "$(or $(SOUND_FORMAT),wav)"

annotate_map: ## Abre o Editor Web de Mapa Semantico (aceita MAP_NAME=... ANNOTATOR_PORT=8765)
	@PY_BIN=$$(python3 -c "import flask, PIL, yaml" 2>/dev/null && echo python3 || echo /usr/bin/python3); \
	"$$PY_BIN" "$(WORKSPACE_ROOT)/src/phd/social_perception/scripts/semantic_map_annotator.py" \
		--workspace-root "$(WORKSPACE_ROOT)" \
		--map-name "$(MAP_NAME)" \
		--port "$(ANNOTATOR_PORT)"
