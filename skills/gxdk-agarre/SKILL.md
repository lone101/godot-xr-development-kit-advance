---
name: gxdk-agarre
description: Hacer objetos que se cogen con las manos en un juego con GXDK Advance — GXDKPickup en la mano, cuerpos agarrables (RigidBody3D, StaticBody3D), puntos de agarre GXDKGrabPoint con poses de dedos GXDKFingerPoses, el panel del editor «GXDK Grab Pose» que coloca la mano y cierra los dedos solos, GXDKShapeGrabPoint para el avatar, snap (GXDKSnapZone) y asas, puertas, cajones, palancas y pomos (GXDKHandle + GXDKHandleJoint). Úsala al crear o arreglar algo cogible o un asa, cuando la mano coge un objeto en mala postura o con los dedos atravesándolo, cuando un objeto no se coge, o para optimizar la física de muchos objetos.
---

# Agarrables y asas con GXDK Advance

Rutas desde la raíz del juego: el kit está en `addons/godot-xr-development-kit/` (abajo,
`<kit>`). Lee `<kit>/DOC/caracteristicas/agarre-y-snap.md` y, según el caso,
`<kit>/DOC/caracteristicas/herramienta-de-agarre.md` o
`<kit>/DOC/caracteristicas/asas-y-articulaciones.md`.

## Un objeto que se coge

1. **La mano:** un `GXDKPickup` hijo de cada `GXDKCollisionHand` del jugador
   (`LeftCollisionHand`, `RightCollisionHand`), con
   `collision_mask = GXDKPhysicsLayers.PICKUP_MASK`. Otras opciones: `grab_action` (`"grip"`),
   `grab_toggle`, `detection_radius` (0,3 m).
2. **El objeto:** un `RigidBody3D` en la capa 2 (`GXDKPhysicsLayers.PICKABLE`) con su
   `CollisionShape3D`. Un `RigidBody3D` con `freeze` o un `StaticBody3D` se cogen «como estáticos»:
   no se mueve el objeto, se mueve el jugador (trepar). `GXDKRigidBodyBehaviour` hijo ajusta
   `pivot_on_primary` y `grab_as_static_body`.
3. **Dónde va la mano** (opcional): uno o varios `GXDKGrabPoint` hijos del cuerpo. `GXDKPickup`
   usa el más cercano a la mano con `left_hand`/`right_hand` que le valga. Sin punto, la mano se
   pone sobre la superficie que toca.
4. Señales: `GXDKPickup.picked_up(by, what)` y `dropped(by, what)`. El objeto recibe
   `picked_up(pickup)` y `dropped(pickup)` si tiene esos métodos.

## Decidir cómo se coge: panel «GXDK Grab Pose»

En el editor, abre la escena del objeto y la pestaña **GXDK Grab Pose** (junto al Inspector).
Después: selecciona el objeto, elige la mano, pulsa **Pick point** y haz clic en el objeto en el
visor. La palma se apoya ahí y los dedos se cierran hasta tocar las formas de colisión. Afina con
el gizmo, los botones y los deslizadores, y guarda la escena: queda en el `GXDKGrabPoint`
(transform + `finger_poses`), que funciona en el juego sin la herramienta. Hace falta un punto por
mano (**Mirror** crea el de la otra). Paso a paso y límites:
`<kit>/DOC/caracteristicas/herramienta-de-agarre.md`. Desde código está `GXDKFingerPoseSolver`
(`create(hand)`, `place_on_surface()`, `solve()`) con `GXDKGrabSurface.from_body(body)`.

## Asas, puertas, cajones, palancas y pomos

`GXDKHandle` (`StaticBody3D`, capa 19) en la pieza que se agarra y `GXDKHandleJoint` en el eje de la
pieza que se mueve, con `motion` = `HINGE`, `SLIDER` o `TWIST`, `axis`, `min_value`/`max_value`,
`value`, `locked`, `return_value` y `return_speed`. Se mueve sin física y nunca arrastra ni lanza
al jugador. Señales: `value_changed`, `limit_reached`, `grabbed`, `released`. Un `GXDKGrabPoint`
hijo del asa manda sobre dónde va la mano.

## Rendimiento (KIT-09)

**No actives ni congeles las físicas por zonas.** Con Jolt, un cuerpo dormido no cuesta casi nada
y activar una zona da picos de varios milisegundos en el Quest. Lo que hay que conseguir es que
los agarrables **se duerman**: bien apoyados, sin `can_sleep = false` y sin moverlos desde un
script en cada frame. `GXDKGrabPoint` y `GXDKRigidBodyBehaviour` avisan en el editor si el cuerpo
tiene `can_sleep` apagado. Para vigilarlo en el casco, añade un `GXDKPhysicsMonitor` y mira el
grupo GXDK de la pestaña *Monitores* del depurador. Medidas: `<kit>/DOC/pruebas/medidas-fisica-por-zonas.md`.

## Errores habituales

- **No se coge:** la máscara del `GXDKPickup` no incluye la capa del objeto, o el objeto no tiene
  forma de colisión.
- **La mano coge en mala postura con una mano:** el `GXDKGrabPoint` sirve para las dos manos, pero
  la pose es de una sola. Haz un punto por mano.
- **Los dedos atraviesan el objeto o no lo tocan:** recalcula en el panel. Si la malla que se ve es
  más pequeña que la colisión, usa un **Finger gap** negativo.
- **El objeto queda desplazado al cogerlo:** el mando estaba dentro del objeto y la mano física se
  quedó fuera. GXDK guarda esa diferencia al coger (por diseño).
- **Con el avatar de `body/`:** para que la mano encaje en la forma, mejor `GXDKShapeGrabPoint`
  (skill `gxdk-avatar`).
