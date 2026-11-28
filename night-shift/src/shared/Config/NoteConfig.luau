--!strict
-- NoteConfig: collectible story notes found in the staff wing, back rooms and
-- warehouse. Each night a few unread notes appear. Found notes are saved and
-- can be re-read from the main menu (ARCHIVE).

export type Note = { id: string, title: string, author: string, text: string }

local NoteConfig = {}

NoteConfig.PerDay = 2

NoteConfig.List = {
	{ id = "N01", title = "Welcome to the night crew", author = "Store management", text = "Congratulations on joining the NIGHT SHIFT MARKET family! Night associates restock the floor between 11 PM and 6 AM. Please work quietly: our neighbours have complained about noise. Thank you for being here to help!" },
	{ id = "N02", title = "Memo: noise policy", author = "R. Hale, night manager", text = "Effective immediately: no radios, no running, no slamming freezer lids. Carts must be pushed SLOWLY. I don't care how it sounds, just follow the policy. Anyone caught making noise after 1 AM will be written up. Or worse." },
	{ id = "N03", title = "Inventory log - aisle 8", author = "Dale R.", text = "Shelves in 8 were full when I clocked in. Came back from break and they were full AGAIN. Somebody restocked them. Nobody else was on shift. Labels all facing perfectly forward. I checked the cameras: nothing." },
	{ id = "N04", title = "Sticky note on the time clock", author = "unknown", text = "If you hear clicking, STOP. Don't run. It can't see you. It only knows where you WERE." },
	{ id = "N05", title = "Maintenance request #4471", author = "Facilities", text = "Freezer B door seal damaged from the INSIDE. Claw-like marks on the lining. Technician refused to finish the job. Please advise. Also: who keeps unplugging the stockroom radio?" },
	{ id = "N06", title = "Lost & found tag", author = "Customer service", text = "Item: 1 employee name tag, 'HI! I'M HERE TO HELP'. Found: hanging from the ceiling in the warehouse, bay 3. No name on the back. It was warm." },
	{ id = "N07", title = "Dale's notebook (torn page)", author = "Dale R.", text = "It used to work here. I'm sure of it. It wears the apron. It stocks the shelves the way they taught us in training. It just never stopped working the night shift." },
	{ id = "N08", title = "Memo: lockers", author = "R. Hale, night manager", text = "Associates are reminded that lockers are for PERSONAL BELONGINGS. Do not hide in the lockers. Do not hold your breath in the lockers. It checks the lockers." },
	{ id = "N09", title = "Security camera log", author = "Night security", text = "02:14 - something tall in aisle 8, facing the shelf. 02:15 - it tilts its head. Toward the break room. Toward ME. I didn't make a sound. Did I?" },
	{ id = "N10", title = "Breaker room warning", author = "Facilities", text = "The main breaker is LOUD when you throw it. If the power goes out, consider waiting for the backup to kick in. Consider it very carefully." },
	{ id = "N11", title = "Hale's resignation (unsent)", author = "R. Hale", text = "I wrote the noise policy for a reason. Corporate says to keep the store open 24/7. They say it is harmless if the quota is met. They say it only wants the shelves stocked. They never stayed until morning." },
	{ id = "N12", title = "Training video transcript", author = "Corporate", text = "...and remember: a good associate is QUIET, HELPFUL and ALWAYS ON THE CLOCK. A good associate never leaves before the shift is done. Say it with me: I'm here to help. I'm here to help. I'm here to--" },
} :: { Note }

NoteConfig.ById = {} :: { [string]: Note }
for _, note in NoteConfig.List do
	NoteConfig.ById[note.id] = note
end

return NoteConfig
