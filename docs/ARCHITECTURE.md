# The big picture

For everyone. No technical knowledge needed.

## In one minute

- **The problem:** modern software normally downloads its parts from the internet. Some places have no internet, for
  example a ship, a factory or a secure site.
- **The idea:** pack *everything* on one USB stick first, like a moving box with every part and tool inside. At the
  other end, nothing is missing, so nothing has to be fetched.
- **The result:** plug the stick into an empty server, start it, and wait. You get a working platform with databases,
  messaging, web traffic handling and graphics card support. The internet is never needed on site.

![Pack with internet, carry on a USB stick, install and run without internet](images/overview.svg)

## What does it take?

| | In the office | On site |
|---|---|---|
| **Internet** | Yes | **No** |
| **Equipment** | One laptop, one 64 GB USB stick | One server with two empty disks, one laptop, one cable |
| **Time** | About 1 hour, mostly waiting | 1 to 2 hours, mostly waiting |
| **Hands-on work** | One command, then write the stick | Plug in, start from the stick, open a web page |

## What happens when

![What the server does from power on to ready](images/timeline.svg)

## How can it work without internet?

Every program on the server has a label that says where it was made, for example "get me from Red Hat's website". The
server carries a list that says: **"whenever something points to that website, look in our own library instead."**
The library is on the server's own disk, copied from the stick.

```mermaid
flowchart LR
    A["A service needs<br/>a program"] --> B["Its label says:<br/>get it from Red Hat"]
    B --> C{"The server checks<br/>its redirect list"}
    C -->|"Use our own copy"| D[("Library on the<br/>server's own disk")]
    D --> E["The program starts"]
    C -.->|"Never works here:<br/>no connection"| F["Internet"]
    style D fill:#fef9c3,stroke:#ca8a04,color:#0f172a
    style E fill:#dcfce7,stroke:#16a34a,color:#0f172a
    style F fill:#f1f5f9,stroke:#94a3b8,color:#64748b
```

Because the library stays on the server, it also works after a restart and after the stick is gone.

## Who does what?

| Part | Think of it as | What it does |
|---|---|---|
| **This project** | The packing list | Says what goes on the stick and how it is set up |
| **Appliance builder** (from Red Hat's OpenShift project) | The packing machine | Downloads everything on the list and makes one file of it |
| **ISO** | The packed box | The one file that goes on the USB stick |
| **OpenShift** | The building manager | Starts the services, watches them, restarts them if they stop |
| **Operators** | Specialist caretakers | One per service. Each knows how to install and look after its own service |
| **Built-in registry** | The library in the basement | Holds a copy of every program, so nothing is downloaded |
| **Your laptop** | The window to look in | Opens the web page. The server doesn't need it to keep running |

## What you get

| Service | What it is for |
|---|---|
| **Kafka** | Passing messages between applications |
| **Postgres** | Storing data in tables |
| **Redis** | Very fast short-term storage |
| **NGINX** | Sending web visitors to the right application |
| **GPU support** | Letting applications use an NVIDIA graphics card, for example for AI |
| **Storage** | Giving each service its own safe space on the data disk |

## Questions people ask

**Has this been tested?** Yes, on cloud servers without internet, including one with an NVIDIA T4 graphics card. The
databases, messaging and graphics card all worked. **Not yet on a real physical server from a USB stick.** That is the next step.

**Does it really never touch the internet?** The server had no internet during our tests, and everything still
installed. You can [check it yourself](INSTALL.md#9-prove-it-works-without-internet).

**What if the power goes out?** The server starts again from its own disk, and the services come back by themselves. We
tested restarts. We didn't test pulling the plug.

**Can it be updated later?** Not by itself. For this proof of concept, a new version means a new stick and a new install.

**Can we use one stick for many servers?** Yes, with a tiny extra file for each server. See [Many servers](MANY-SERVERS.md).

**Is it ready for production?** No. It proves the idea works. What is still missing is in
[Tech debt and known limits](TECH-DEBT.md).

Want the details? Read [How it works](HOW-IT-WORKS.md).
