#!/usr/bin/env python3
"""Faux relais SMTP : note l'expéditeur, refuse celui qui contient « refuse »."""
import socketserver


class Relais(socketserver.StreamRequestHandler):
    def dire(self, ligne):
        self.wfile.write(ligne.encode() + b"\r\n")

    def handle(self):
        self.dire("220 relais")
        for brut in self.rfile:
            ligne = brut.decode(errors="replace").strip()
            mot = ligne[:4].upper()
            if mot in ("EHLO", "HELO"):
                self.dire("250 relais")
            elif mot == "MAIL":
                if "refuse" in ligne:
                    self.dire("554 5.7.1 expediteur refuse")
                    continue
                with open("/tmp/recus", "a") as recus:
                    recus.write(ligne + "\n")
                self.dire("250 ok")
            elif mot == "DATA":
                self.dire("354 envoyez")
                for corps in self.rfile:
                    if corps.rstrip(b"\r\n") == b".":
                        break
                self.dire("250 ok")
            elif mot == "QUIT":
                self.dire("221 au revoir")
                return
            else:
                self.dire("250 ok")


socketserver.ThreadingTCPServer.allow_reuse_address = True
socketserver.ThreadingTCPServer(("127.0.0.1", 2525), Relais).serve_forever()
