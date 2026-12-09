


https://github.com/user-attachments/assets/c0f6180f-2cc9-46b1-8846-504d163c2eed


# Galley Burger – Don't Crash the Plane!

The client-side animation for the burger mini-game in the Roblox game **Don't Crash the Plane!**.

The server sets a `Step` attribute on the kitchen (Grill → Cook → Flip → Cook2 → Take → Stack → Pick → Serve), and `BurgerClient.lua` plays the matching animation locally:

- the rail lid swings open and the grill heats up
- the raw patty lands with a squash and steam
- the spatula flips the patty, and the cheese melts on top
- lettuce, tomato, onion, pickles, a ketchup squeeze and the top bun stack up, and then the bell rings
- a passenger eats the burger in three bites
- a burnt patty turns black, smokes and gets thrown away

## Requirements
To run it, the place also needs `ReplicatedStorage.Config`, `ReplicatedStorage.BurgerB2Data`, the models in `ReplicatedStorage.BurgerB2`, and the server module that sets the steps.

