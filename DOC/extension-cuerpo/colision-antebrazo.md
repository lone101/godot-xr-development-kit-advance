# Colisión del antebrazo: `AntebrazoColisionXR`

> **Cuándo leer:** el antebrazo del avatar atraviesa cosas o la mano frena de forma rara.
> **Fuentes:** `addons/gxdk_cuerpo_xr/antebrazo_colision_xr.gd` (264 líneas). Decisión: DEC-149.

## Problema

GXDK solo da colisión a la mano (palma y falanges). El antebrazo del avatar sale del IK y
atravesaba mesas y paredes.

## Opciones probadas

| Opción | Resultado |
|---|---|
| Fork de GXDK para dar brazo a su mano | Descartada: no hacía falta. |
| Antebrazo como `RigidBody3D` con fuerzas | **No vale.** Al trasladarse, el codo también se movía y el brazo visible seguía cruzando; girando sobre el codo resbalaba de lado, y el bucle codo→mano→IK lo amplificaba hasta saltar al otro lado. |
| **Palanca cinemática** sobre el codo | **Elegida.** Determinista y estable al parar el mando. |

## Cómo funciona

Es un `ShapeCast3D` con `enabled = false`: solo usa su forma (cápsula), su máscara y su gizmo.

1. Cada paso de física gira la cápsula **sobre el codo del IK** hacia la muñeca que pondría el mando,
   a pasos de `paso_barrido` (2,5 cm) desde la última dirección libre, y consulta el espacio físico.
2. Se para en el primer choque y **resbala una vez** por la superficie.
3. Si el codo la mete en algo, se despega por la normal; si no puede, no frena.
4. Lo que la muñeca se queda atrás (`get_desvio()`) lo suma `ManoColisionXR` a su objetivo. El IK
   sigue a esa mano, así que el antebrazo visible va del codo a una muñeca que no ha cruzado nada.

## Reglas

- Solo la frenan los cuerpos **estáticos y los rígidos congelados** de `collision_mask`. Los
  rígidos sueltos (que empuja la mano) y los `CharacterBody3D` no.
- **No es un cuerpo**: no empuja nada y ningún `Area3D`, rayo ni proyectil la ve.
- Los choques del `tramo_mano` (20 %) junto a la muñeca son de la mano y no frenan. Si frenaran,
  una mano contra una pared arrastraría el brazo por ella.
- El brazo (hombro→codo) queda fuera.
- Sin brazos del avatar (`MANOS_GXDK`) no actúa.

## Ajustes

| Propiedad | Por defecto | |
|---|---|---|
| `lado` | 0 | 0 izquierdo, 1 derecho. |
| `mano_path`, `cuerpo_path` | — / `../CuerpoJugadorXR` | |
| `cobertura` | 0,85 | Parte del antebrazo, desde la muñeca, que choca (deja el codo fuera). |
| `margen_muneca` | 0,02 m | Hueco hasta la zona de la mano. |
| `tramo_mano` | 0,2 | |
| `paso_barrido` | 0,025 m | Menos = más fino y más caro. |
| `distancia_salto` | 0,6 m | Si la muñeca se queda más atrás, deja de frenar (teletransportes). |
| `zona_muerta` | 0,003 m | Evita temblores. |
| `shape` | cápsula r 0,035, h 0,2 | `resource_local_to_scene`. |

Pruebas sin casco con mandos simulados: `poc/colision_manos/prueba_antebrazo.tscn` y
`prueba_manos_stage.tscn` del proyecto consumidor.
