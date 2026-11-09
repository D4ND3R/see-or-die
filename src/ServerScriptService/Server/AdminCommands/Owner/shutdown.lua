-- Comando de admin "shutdown" (grupo Owner); lo que hace está en shutdownServer
return {
	Name = "shutdown",
	Aliases = {  },
	Description = "Kicks everyone (the server closes).",
	Group = "Owner",
	Args = {
		{ Type = "string", Name = "Message", Description = "Shown to everyone.", Default = "The server is restarting. Please rejoin!" },
	},
}
