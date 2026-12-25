import 'package:flutter/widgets.dart';

/// Centralized typed constants for all 21 production 3D WebP sprites
/// extracted into `assets/images/3d/`.
class AppAssets {
  AppAssets._();

  static const String _dir = 'assets/images/3d';
  static const String _carsDir = 'assets/images/cars';

  // Characters & Branding
  static const String explorerBoy = '$_dir/explorer_boy.webp';
  static const String helperRobot = '$_dir/helper_robot.webp';
  static const String spaceship = '$_dir/spaceship.webp';
  static const String appLogo = '$_dir/app_logo.webp';

  // Arabic/Islamic Island Buildings
  static const String buildingVillageHouse = '$_dir/building_village_house.webp';
  static const String buildingWindTower = '$_dir/building_wind_tower.webp';
  static const String buildingCastleSchool = '$_dir/building_castle_school.webp';
  static const String buildingAnimalPark = '$_dir/building_animal_park.webp';
  static const String buildingSouqMarket = '$_dir/building_souq_market.webp';
  static const String buildingHarborBoat = '$_dir/building_harbor_boat.webp';
  static const String buildingObservatory = '$_dir/building_observatory.webp';

  // Galaxy Defender Meteors
  static const String meteorRock = '$_dir/meteor_rock.webp';
  static const String meteorFire = '$_dir/meteor_fire.webp';
  static const String meteorIce = '$_dir/meteor_ice.webp';
  static const String meteorGold = '$_dir/meteor_gold.webp';
  static const String meteorExplode = '$_dir/meteor_explode.webp';

  // Rewards, HUD & Power-Ups
  static const String treasureChest = '$_dir/treasure_chest.webp';
  static const String goldCoin = '$_dir/gold_coin.webp';
  static const String rewardStar = '$_dir/reward_star.webp';
  static const String heartEnergy = '$_dir/heart_energy.webp';
  static const String powerupFreeze = '$_dir/powerup_freeze.webp';
  static const String powerup5050 = '$_dir/powerup_5050.webp';

  /// All 13 Iraqi Street car 3D isometric sprites.
  static const List<String> carSprites = [
    '$_carsDir/car_qq.webp',
    '$_carsDir/car_elantra_2005.webp',
    '$_carsDir/car_volvo_240.webp',
    '$_carsDir/car_sunny.webp',
    '$_carsDir/car_optra.webp',
    '$_carsDir/car_sonata.webp',
    '$_carsDir/car_cherokee.webp',
    '$_carsDir/car_tucson_2016.webp',
    '$_carsDir/car_hilux.webp',
    '$_carsDir/car_sorento.webp',
    '$_carsDir/car_charger.webp',
    '$_carsDir/car_byd_seal.webp',
    '$_carsDir/car_land_cruiser.webp',
  ];

  /// All 17 rear-chase sprites (13 player cars + 4 Iraqi NPC traffic cars).
  static const List<String> carRearSprites = [
    '$_carsDir/car_qq_rear.webp',
    '$_carsDir/car_elantra_2005_rear.webp',
    '$_carsDir/car_volvo_240_rear.webp',
    '$_carsDir/car_sunny_rear.webp',
    '$_carsDir/car_optra_rear.webp',
    '$_carsDir/car_sonata_rear.webp',
    '$_carsDir/car_cherokee_rear.webp',
    '$_carsDir/car_tucson_2016_rear.webp',
    '$_carsDir/car_hilux_rear.webp',
    '$_carsDir/car_sorento_rear.webp',
    '$_carsDir/car_charger_rear.webp',
    '$_carsDir/car_byd_seal_rear.webp',
    '$_carsDir/car_land_cruiser_rear.webp',
    '$_carsDir/npc_elantra_taxi_rear.webp',
    '$_carsDir/npc_saipa_rear.webp',
    '$_carsDir/npc_peugeot_405_rear.webp',
    '$_carsDir/npc_sportage_rear.webp',
  ];

  /// All 22 WebP sprites for zero-flicker startup precaching.
  static const List<String> allSprites = [
    explorerBoy,
    helperRobot,
    spaceship,
    appLogo,
    buildingVillageHouse,
    buildingWindTower,
    buildingCastleSchool,
    buildingAnimalPark,
    buildingSouqMarket,
    buildingHarborBoat,
    buildingObservatory,
    meteorRock,
    meteorFire,
    meteorIce,
    meteorGold,
    meteorExplode,
    treasureChest,
    goldCoin,
    rewardStar,
    heartEnergy,
    powerupFreeze,
    powerup5050,
  ];

  /// Pre-caches every 3D WebP sprite and all 13 car sprites into Flutter's
  /// ImageCache to prevent first-frame pop-in flicker across all 7 games.
  /// Gracefully falls back to `.png` if a `.webp` car sprite is absent.
  static Future<void> precacheAll(BuildContext context) async {
    await Future.wait([
      ...allSprites.map(
        (path) => precacheImage(AssetImage(path), context).catchError((_) {}),
      ),
      ...carSprites.map((path) async {
        try {
          await precacheImage(AssetImage(path), context);
        } catch (_) {
          if (path.endsWith('.webp') && context.mounted) {
            final pngFallback = path.replaceFirst('.webp', '.png');
            await precacheImage(AssetImage(pngFallback), context)
                .catchError((_) {});
          }
        }
      }),
      ...carRearSprites.map((path) async {
        try {
          await precacheImage(AssetImage(path), context);
        } catch (_) {}
      }),
    ]);
  }
}
