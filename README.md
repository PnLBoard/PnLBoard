# PnL Board - all your MT5 accounts on one screen

[اردو گائیڈ](README_Urdu.md)

Tired of logging in to one account after another just to check your balance?
PnL Board shows all your MetaTrader 5 accounts together on your Android phone, with their combined balance, equity and floating profit/loss.

## Screenshots

The accounts shown are made-up demo data.

<p align="center" dir="ltr">
<img src="screen_overview.jpg" width="220" alt="Overview">
<img src="screen_calendar.jpg" width="220" alt="Calendar">
<img src="screen_history.jpg" width="220" alt="History">
<img src="screen_reports.jpg" width="220" alt="Reports">
</p>

## Features
- Total balance, equity and open P&L of all accounts
- Separate card for every account
- Open buy and sell positions and lots
- Daily profit and loss calendar
- Trade history with weekly, monthly, yearly and custom date filters
- View calendar, history and reports for all accounts together or one account at a time
- Performance reports
- Day and night themes
- Choose your own currency from 160+ world currencies
- Total balance shown in your currency, with USD underneath

## How it works
MT5 (reporter EA) -> PnL Board Server on your PC or VPS -> app on your phone

## Requirements
- Android 8 or newer
- MetaTrader 5 on a Windows PC or VPS that stays switched on
- No Python needed

## Step 1 - Start the server (Windows)
1. Open the Releases page of this project and download `PnLBoardServer.exe`.
2. Make a folder `C:\PnLBoard` and move the file into it.
3. Double-click it. If Windows SmartScreen appears, click **More info**, then **Run anyway**.
4. If Windows Firewall asks, click **Allow access**.
5. A black window shows your **TOKEN** and address. Keep this window open. The token is also saved in `server_config.txt`.

On a VPS (or if the phone cannot connect), open the port. Open Command Prompt as administrator and run:

    netsh advfirewall firewall add rule name="PnL Board" dir=in action=allow protocol=TCP localport=8765

Some VPS providers also have their own firewall in their control panel. Open TCP port 8765 there too.

To start the server automatically after sign-in: press Win+R, type `shell:startup`, and put a shortcut to `PnLBoardServer.exe` in that folder.

## Step 2 - Add the reporter EA to MT5 (repeat for every account)
1. In MT5 choose **File > Open Data Folder**, then open `MQL5\Experts`.
2. Copy `PnLBoardReporter.mq5` there.
3. Double-click it to open MetaEditor and press **F7**. It should say 0 errors.
4. In MT5 go to **Tools > Options > Expert Advisors**, tick **Allow WebRequest for listed URL** and add `http://127.0.0.1:8765`.
5. Open an extra chart, refresh the Navigator and drag **PnLBoardReporter** onto it. One chart holds one EA, so do not use the chart of your trading EA.
6. In Inputs set `InpToken` to your token and `InpName` to a name you like.
7. The panel on the chart should show **Connected**.

If the server is on a different computer from MT5, put that computer's address in `InpUrl` and in the WebRequest list.

## Step 3 - Install the app
1. On your phone download `PnLBoard.apk` from the Releases page.
2. Open it and allow installation from this source if asked.
3. Open PnL Board, go to **Settings**, enter the server address (for example `http://YOUR_SERVER_IP:8765`) and the token, then tap **Save & Connect**.
4. Choose your currency and set the hour your trading day starts.
5. In Android settings, remove battery restrictions for PnL Board and allow background data. Otherwise accounts may look offline.

### Which address do I enter?
- **VPS:** the public IP address of the VPS.
- **Home PC, phone on the same Wi-Fi:** the address shown in the server window.
- **Home PC, from anywhere:** install [Tailscale](https://tailscale.com) on the PC and the phone, sign in to both with the same account, and use the PC's Tailscale address (starts with 100.).

## Trading day
The app starts a new day at the hour you choose, in your phone's time. To match MT5 days, choose the time on your phone when your broker's server reaches midnight. Sunday trades can be merged into Monday or kept separate.

## Troubleshooting
| Problem | What to check |
|---|---|
| EA shows WebRequest error 4014 | The address is missing from the WebRequest list |
| EA shows another WebRequest error | Is the server window open? Are address and port correct? |
| Wrong token | Copy the token again from `server_config.txt` |
| App cannot reach the server | Firewall, VPS provider firewall, address and port |
| Account shows offline | Is MT5 running with the EA attached? Check battery settings |

To remove an old account, detach its EA, wait a few seconds, then hold its card in the app.

## Updating
Close the server, replace `PnLBoardServer.exe`, and start it again. Keep `server_config.txt` and `dashboard.db`. Install a new app version over the old one.

## Privacy and security
- Your trading data goes only to your own computer or VPS.
- The app downloads exchange rates from [ExchangeRate-API](https://www.exchangerate-api.com).
- The reporter EA is read-only: it cannot open, change or close trades. Its source code is included.
- Never share your token. Anyone who has it can read your data.
- The connection is plain HTTP and is not encrypted. For better protection use Tailscale instead of opening the port to the internet.

PnL Board only displays information. It is not trading advice. Free to use.
